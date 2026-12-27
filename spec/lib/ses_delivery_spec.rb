# frozen_string_literal: true

require 'rails_helper'
require 'open3'

# config/initializers/mailer.rb only runs its body when AWS credentials are set,
# so boot a second copy of the app with made-up ones.
RSpec.describe 'SES mail delivery' do
  let(:env) do
    {
      'RAILS_ENV' => 'test',
      'AWS_ACCESS_KEY_ID' => 'AKIAMADEUPEXAMPLE000',
      'AWS_SECRET_ACCESS_KEY' => 'made-up-secret',
      'AWS_REGION' => 'eu-west-1'
    }
  end

  # Sends one message against a stubbed SES client and reports what was used.
  let(:script) do
    <<~RUBY
      Aws.config[:stub_responses] = true
      message = ActionMailer::Base.mail(from: 'from@example.com', to: 'to@example.com', subject: 'Hi', body: 'Hi')
      message.deliver_now
      settings = message.delivery_method.settings
      puts({
        delivery_method: ActionMailer::Base.delivery_method,
        mailer: message.delivery_method.class.name,
        region: settings[:region],
        access_key_id: settings[:credentials]&.access_key_id,
        secret_access_key: settings[:credentials]&.secret_access_key,
        message_id_set: message.header[:ses_message_id].present?
      }.to_json)
    RUBY
  end

  it 'boots and sends through SES with the configured region and credentials' do
    stdout, stderr, status = Open3.capture3(env, 'bin/rails', 'runner', script, chdir: Rails.root.to_s)

    expect(status).to be_success, stderr
    expect(JSON.parse(stdout.lines.last)).to eq(
      'delivery_method' => 'ses',
      'mailer' => 'Aws::ActionMailer::SES::Mailer',
      'region' => 'eu-west-1',
      'access_key_id' => 'AKIAMADEUPEXAMPLE000',
      'secret_access_key' => 'made-up-secret',
      'message_id_set' => true
    )
  end
end
