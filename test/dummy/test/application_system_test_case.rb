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

# Chrome reports stale elements as UnknownError rather than StaleElementReferenceError.
# Convert it so Capybara's synchronize retry logic kicks in instead of raising.
#
# Both Capybara::Selenium::Node (base) and Capybara::Selenium::ChromeNode must be patched:
# - Node covers methods not overridden by ChromeNode
# - ChromeNode covers its own overrides (click, disabled?, select_option, send_keys, visible?, etc.)
# The rescue only fires on Chrome's specific message, so it is safe for all other drivers.
STALE_DOM_MESSAGE = 'Node with given id does not belong to the document'

chrome_stale_fix = Module.new do
  %i[
    visible? obscured? disabled? readonly? multiple? selected? checked?
    content_editable? visible_text all_text value tag_name path rect style
    click right_click double_click hover send_keys
    set select_option unselect_option drag_to drop
  ].each do |method_name|
    define_method(method_name) do |*args, **kwargs, &block|
      super(*args, **kwargs, &block)
    rescue Selenium::WebDriver::Error::UnknownError => e
      raise unless e.message.include?(STALE_DOM_MESSAGE)

      raise Selenium::WebDriver::Error::StaleElementReferenceError, e.message
    end
  end

  # [] cannot use super: Node#[] already rescues WebDriverError (parent of UnknownError),
  # which would swallow the error before we can convert it. Call native directly instead.
  def [](name)
    native.attribute(name.to_s)
  rescue Selenium::WebDriver::Error::UnknownError => e
    if e.message.include?(STALE_DOM_MESSAGE)
      raise Selenium::WebDriver::Error::StaleElementReferenceError,
            e.message
    end

    nil
  rescue Selenium::WebDriver::Error::WebDriverError
    nil
  end
end

Capybara::Selenium::Node.prepend(chrome_stale_fix)
Capybara::Selenium::ChromeNode.prepend(chrome_stale_fix)

# Capybara::Selenium::Find is included in both Driver and Node and performs batch JS calls
# (filter_by_text, gather_hints) that pass element arrays to execute_script. Chrome throws
# UnknownError (not StaleElementReferenceError) when those elements are stale.
#
# - filter_by_text: re-raise as StaleElementReferenceError so synchronize retries the find
# - gather_hints: return [] (same as the existing StaleElementReferenceError rescue)
chrome_find_stale_fix = Module.new do
  def filter_by_text(elements, texts)
    super
  rescue Selenium::WebDriver::Error::UnknownError => e
    raise unless e.message.include?(STALE_DOM_MESSAGE)

    raise Selenium::WebDriver::Error::StaleElementReferenceError, e.message
  end

  def gather_hints(elements, **kwargs)
    super
  rescue Selenium::WebDriver::Error::UnknownError => e
    raise unless e.message.include?(STALE_DOM_MESSAGE)

    []
  end
end

Capybara::Selenium::Find.prepend(chrome_find_stale_fix)

class ApplicationSystemTestCase < ActionDispatch::SystemTestCase
  # driven_by :selenium, using: :headless_chrome, screen_size: [1024, 768]
  driven_by :selenium, using: :headless_chrome, screen_size: [1024, 768]
  Capybara.server = :puma, { Silent: true }
end
