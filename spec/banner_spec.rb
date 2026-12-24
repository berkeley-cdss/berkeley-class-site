# frozen_string_literal: true

# Check which site-wide banner shows before, during, and after the semester.
# See _includes/header_custom.html

require 'spec_helper'

build_jekyll_site!

RSpec.describe 'Site banner', :js, type: :feature do
  let(:first_day) { Date.iso8601(site_config['semester_start_date'].to_s) }
  let(:last_day) { Date.iso8601(site_config['semester_end_date'].to_s) }
  let(:pre_semester_text) { 'Until the first day of classes, information on this site is subject to change.' }
  let(:fake_date_scripts) { [] }

  # The browser is shared with the other specs, so put the real date back.
  after do
    fake_date_scripts.each { |id| cdp('Page.removeScriptToEvaluateOnNewDocument', identifier: id) }
  end

  def cdp(command, **params)
    page.driver.browser.execute_cdp(command, **params)
  end

  # Make the browser think it is the given local time, then open the home page.
  def visit_at(date, time)
    script = <<~JS
      window.Date = class extends Date {
        constructor(...args) {
          if (args.length) { super(...args); } else { super('#{date}T#{time}'); }
        }
      };
    JS
    fake_date_scripts << cdp('Page.addScriptToEvaluateOnNewDocument', source: script)['identifier']
    visit("#{site_config['baseurl']}/")
  end

  def edge(selector, side)
    page.evaluate_script("document.querySelector('#{selector}').getBoundingClientRect().#{side}")
  end

  it 'says information may change until the first day of classes' do
    visit_at(first_day - 1, '23:59:00')
    expect(page).to have_css('.site-banner', count: 1, text: pre_semester_text)
  end

  it 'shows no banner from the first day' do
    visit_at(first_day, '00:01:00')
    expect(page).to have_no_css('.site-banner')
  end

  it 'shows no banner through the last day' do
    visit_at(last_day, '23:59:00')
    expect(page).to have_no_css('.site-banner')
  end

  it 'says the site is archived after the last day' do
    visit_at(last_day + 1, '00:01:00')
    expect(page).to have_css('.site-banner', count: 1, text: 'This site is archived.')
  end

  it 'does not cover the sidebar button' do
    visit_at(first_day - 1, '12:00:00')
    expect(edge('.sidebar-toggle', 'top')).to be >= edge('.site-banner', 'bottom')
  end

  context 'when on a phone' do
    before do
      cdp('Emulation.setDeviceMetricsOverride', width: 375, height: 800, deviceScaleFactor: 1, mobile: true)
      visit_at(first_day - 1, '12:00:00')
    end

    after { cdp('Emulation.clearDeviceMetricsOverride') }

    it 'shows the banner' do
      expect(page).to have_css('.site-banner', text: pre_semester_text)
    end

    it 'does not cover the top of the page' do
      expect(edge('.side-bar', 'top')).to be >= edge('.site-banner', 'bottom')
    end
  end

  %w[light dark].each do |theme|
    it "is accessible before the semester in #{theme} mode" do
      visit_at(first_day - 1, '12:00:00')
      page.execute_script("jtd.setTheme('#{theme}')")
      expect(page).to be_axe_clean
        .according_to(:wcag2a, :wcag2aa, :wcag21a, :wcag21aa, :wcag22aa, :'best-practice', :section508)
    end
  end
end
