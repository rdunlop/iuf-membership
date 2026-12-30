# frozen_string_literal: true

require 'rails_helper'
require 'paypal_server_sdk'

RSpec.describe PaypalConfirmer, type: :model do
  let(:fake_order) do
    PaypalServerSdk::Order.from_hash(
      { 'id' => '0AL45934301345841',
        'status' => 'COMPLETED',
        'payment_source' =>
        { 'paypal' =>
          { 'email_address' => 'robin@dunlopweb.com', 'account_id' => 'MRZ2H2XHNMAC8', 'account_status' => 'UNVERIFIED',
            'name' => { 'given_name' => 'rbin', 'surname' => 'dunlop' }, 'address' => { 'country_code' => 'US' } } },
        'purchase_units' =>
        [{ 'reference_id' => 'default',
           'payments' =>
           { 'captures' =>
             [{ 'id' => '5RK42426ND6227427',
                'status' => 'PENDING',
                'status_details' => { 'reason' => 'RECEIVING_PREFERENCE_MANDATES_MANUAL_ACTION' },
                'amount' => { 'currency_code' => 'EUR', 'value' => '15.00' },
                'final_capture' => true,
                'seller_protection' => { 'status' => 'ELIGIBLE', 'dispute_categories' => %w[ITEM_NOT_RECEIVED UNAUTHORIZED_TRANSACTION] },
                'custom_id' => member.id,
                'links' =>
                [{ 'href' => 'https://api.sandbox.paypal.com/v2/payments/captures/5RK42426ND6227427', 'rel' => 'self', 'method' => 'GET' },
                 { 'href' => 'https://api.sandbox.paypal.com/v2/payments/captures/5RK42426ND6227427/refund', 'rel' => 'refund', 'method' => 'POST' },
                 { 'href' => 'https://api.sandbox.paypal.com/v2/checkout/orders/0AL45934301345841', 'rel' => 'up', 'method' => 'GET' }],
                'create_time' => '2025-01-07T17:06:04Z',
                'update_time' => '2025-01-07T17:06:04Z' }] } }],
        'payer' => { 'name' => { 'given_name' => 'rbin', 'surname' => 'dunlop' }, 'email_address' => 'robin@dunlopweb.com', 'payer_id' => 'MRZ2H2XHNMAC8',
                     'address' => { 'country_code' => 'US' } },
        'links' => [{ 'href' => 'https://api.sandbox.paypal.com/v2/checkout/orders/0AL45934301345841', 'rel' => 'self', 'method' => 'GET' }] }
    )
  end

  context 'when a matching member exists' do
    let!(:member) { create(:member) }

    it 'creates a payment' do
      described_class.new.create_payment(fake_order)
      expect(Payment.count).to eq(1)
    end

    context 'when the member already has an OLD payment' do
      let!(:payment) { create(:payment, member: member, start_date: 3.years.ago) }

      it 'creates a payment with start_date = created_at' do
        described_class.new.create_payment(fake_order)
        expect(Payment.last.start_date).to eq(Payment.last.created_at)
      end
    end

    context 'when the member has an ACTIVE payment' do
      let!(:payment) { create(:payment, member: member, start_date: 1.day.ago) }

      it 'creates a payment with start_date = expiration_date' do
        described_class.new.create_payment(fake_order)
        expect(Payment.last.start_date.to_date).to eq(payment.expiration_date.to_date)
      end
    end
  end

  # These use the real SDK classes: only the HTTP transport is replaced, so a
  # renamed or removed SDK method fails here. No request can reach PayPal, as the
  # test adapter raises on anything which is not stubbed.
  describe 'calls to PayPal' do
    let(:stubs) { Faraday::Adapter::Test::Stubs.new }
    let(:json) { { 'Content-Type' => 'application/json' } }
    let(:order_id) { '0AL45934301345841' }
    let(:capture_path) { "/v2/checkout/orders/#{order_id}/capture" }

    before do
      connection = Faraday.new do |faraday|
        faraday.request :url_encoded
        faraday.adapter :test, stubs
      end
      allow(PaypalServerSdk::Client).to receive(:new).and_wrap_original do |original, **options|
        original.call(**options, connection: connection)
      end

      stubs.post('/v1/oauth2/token') do
        [200, json, { access_token: 'TOKEN', token_type: 'Bearer', expires_in: 3600 }.to_json]
      end
    end

    describe '#capture' do
      context 'when PayPal captures the order' do
        let!(:member) { create(:member) }
        let(:request_headers) { {} }

        before do
          stubs.post(capture_path) do |env|
            request_headers.merge!(env.request_headers)
            [201, json, fake_order.to_hash.to_json]
          end
        end

        it 'returns the order' do
          result = described_class.new.capture(order_id)

          expect(result).to be_a(PaypalServerSdk::Order)
          expect(result.id).to eq(order_id)
          stubs.verify_stubbed_calls
        end

        it 'asks for the full order in the response' do
          described_class.new.capture(order_id)

          expect(request_headers).to include('Prefer' => 'return=representation', 'Authorization' => 'Bearer TOKEN')
        end

        it 'returns an order which can be recorded as a payment' do
          described_class.new.create_payment(described_class.new.capture(order_id))

          expect(member.payments.last).to have_attributes(order_id: order_id, amount_cents: 1500, currency: 'EUR',
                                                          received_at: Time.zone.parse('2025-01-07T17:06:04Z'))
        end
      end

      context 'when PayPal refuses the capture' do
        before do
          stubs.post(capture_path) do
            [422, json, { name: 'UNPROCESSABLE_ENTITY', message: 'Declined', debug_id: 'abc' }.to_json]
          end
        end

        it 'returns false and reports the error' do
          expect(Rollbar).to receive(:error).with(an_instance_of(PaypalServerSdk::ErrorException))

          expect(described_class.new.capture(order_id)).to be(false)
          stubs.verify_stubbed_calls
        end
      end

      context 'when PayPal answers with an unexpected success status' do
        before do
          stubs.post(capture_path) { [202, json, { id: order_id }.to_json] }
        end

        it 'returns false and reports the attempt' do
          expect(Rollbar).to receive(:debug).with('Unsuccessful paypal capture attempt', anything)

          expect(described_class.new.capture(order_id)).to be(false)
        end
      end

      context 'when the request raises' do
        before do
          stubs.post(capture_path) { raise Faraday::ConnectionFailed, 'connection refused' }
        end

        it 'returns false and reports the error' do
          expect(Rollbar).to receive(:error).with(an_instance_of(Faraday::ConnectionFailed))

          expect(described_class.new.capture(order_id)).to be(false)
        end
      end
    end

    describe '#get_order_details' do
      let(:member) { create(:member) }

      before do
        stubs.get("/v2/checkout/orders/#{order_id}") { [200, json, fake_order.to_hash.to_json] }
      end

      it 'returns the order' do
        expect(described_class.new.get_order_details(order_id).id).to eq(order_id)
        stubs.verify_stubbed_calls
      end
    end
  end
end
