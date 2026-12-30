# frozen_string_literal: true

require 'action_dispatch/system_testing/server'
require 'capybara/rspec'
require 'selenium/webdriver'
require 'capybara/selenium/driver'
require 'capybara/selenium/driver_specializations/chrome_driver'

# Chrome 158 rejects the '*' origin that Capybara 3.40.0 uses to reset the browser
# between specs, so clear the cookies instead. Remove once a Capybara release has
# the fix: https://github.com/teamcapybara/capybara/issues/2865
module ClearCookiesOnReset
  private

  def execute_cdp(cmd, params = {})
    return super unless cmd == 'Storage.clearDataForOrigin' && params[:origin] == '*'

    super('Network.clearBrowserCookies')
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ClearCookiesOnReset)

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
