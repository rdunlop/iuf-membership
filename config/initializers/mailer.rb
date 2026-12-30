# frozen_string_literal: true

if Rails.configuration.aws_access_key_id
  creds = Aws::Credentials.new(
    Rails.configuration.aws_access_key_id,
    Rails.configuration.aws_secret_access_key
  )

  ActionMailer::Base.add_delivery_method(:ses,
                                         Aws::ActionMailer::SES::Mailer,
                                         credentials: creds,
                                         region: Rails.configuration.aws_region)

  ActionMailer::Base.delivery_method = :ses
end
