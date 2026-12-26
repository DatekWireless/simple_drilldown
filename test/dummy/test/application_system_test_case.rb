# frozen_string_literal: true

require 'test_helper'

# Chrome 158 refuses the origin '*' that Capybara 3.40 clears storage for after every test, so each test
# errors in teardown.  The cookies are cleared for every origin, and the rest for the test server, the only
# origin the tests visit.  Remove once Capybara clears storage another way.
module ClearStorageWithoutWildcardOrigin
  private

  def execute_cdp(cmd, params = {})
    return super unless cmd == 'Storage.clearDataForOrigin' && params[:origin] == '*'

    super('Network.clearBrowserCookies')
    storage_types = params[:storageTypes].split(',') - ['cookies']
    return if storage_types.empty? || !(server = Capybara.current_session.server)

    super(cmd, origin: server.base_url, storageTypes: storage_types.join(','))
  end
end
Capybara::Selenium::Driver::ChromeDriver.prepend(ClearStorageWithoutWildcardOrigin)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  # driven_by :selenium, using: :headless_chrome, screen_size: [1024, 768]
  driven_by :selenium, using: :headless_chrome, screen_size: [1024, 768]
  Capybara.server = :puma, { Silent: true }
end
