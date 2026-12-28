# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Rollbar configuration' do
  describe 'request data of a signed-in user' do
    let(:user) { FactoryBot.create(:user) }
    let(:request_data) do
      extractor = Class.new { include Rollbar::RequestDataExtractor }.new
      extractor.extract_request_data_from_rack(request.env)
    end

    before do
      post user_session_path, params: { user: { email: user.email, password: user.password, remember_me: '1' } }
      get members_path
    end

    it 'is built from a signed-in request with session and remember-me cookies' do
      expect(request.cookies.keys).to include('_iuf_session', 'remember_user_token')
      expect(request.session.to_hash).to include('warden.user.user.key')
    end

    it 'does not include the cookie values' do
      %w[_iuf_session remember_user_token].each do |name|
        # raw and URL-decoded forms of the value
        value = request.cookies.fetch(name)
        expect(request_data.to_s).not_to include(value)
        expect(request_data.to_s).not_to include(cookies[name])
      end
    end

    it 'does not include any part of the password hash' do
      expect(request_data.to_s).not_to include(user.authenticatable_salt)
    end
  end

  it 'ignores requests with an invalid MIME type' do
    expect(Rollbar.configuration.exception_level_filters)
      .to include('ActionDispatch::Http::MimeNegotiation::InvalidType' => 'ignore')
  end
end
