# frozen_string_literal: true

require 'action_dispatch/system_testing/server'
require 'capybara/rspec'
require 'selenium/webdriver'

Capybara.server = :puma, { Silent: true }

RSpec.configure do |config|
  config.before(:each, type: :system) do
    driven_by :rack_test
  end

  config.before(:each, type: :system, js: true) do
    # CI runs Chrome on the same machine. Locally it runs in the `chrome` container,
    # which has to reach the test server on this container's own address.
    remote = {}
    unless ENV['CI']
      remote = { browser: :remote, url: 'http://chrome:4444/wd/hub' }
      Capybara.server_host = '0.0.0.0'
      Capybara.server_port = 4000
      Capybara.app_host = "http://#{Socket.ip_address_list.detect(&:ipv4_private?).ip_address}:4000"
    end

    driven_by :selenium, using: :headless_chrome, options: remote do |options|
      # The layout loads the PayPal SDK. No spec may depend on reaching it.
      options.add_argument('--host-resolver-rules=MAP *.paypal.com 127.0.0.1:9')
    end
  end
end
