# frozen_string_literal: true

# Check which site-wide banner shows before, during, and after the semester, and that it fits with the rest of the page.
# See _includes/header_custom.html

require 'spec_helper'

build_jekyll_site!

RSpec.describe 'Site banner', :js, type: :feature do
  let(:first_day) { Date.iso8601(site_config['semester_start_date'].to_s) }
  let(:last_day) { Date.iso8601(site_config['semester_end_date'].to_s) }
  let(:archive_text) { 'This site is archived and retained exclusively for reference.' }
  let(:pre_semester_text) { 'Until the first day of classes, information on this site is subject to change.' }
  let(:fake_date_scripts) { [] }

  # The browser is shared with the other specs, so put the real date and size back.
  after do
    fake_date_scripts.each { |id| cdp('Page.removeScriptToEvaluateOnNewDocument', identifier: id) }
    cdp('Emulation.clearDeviceMetricsOverride')
  end

  def cdp(command, **params)
    page.driver.browser.execute_cdp(command, **params)
  end

  # Make the browser think it is the given local time, then open the home page.
  # Set config_date to replace the dates the page reads from _config.yml.
  def visit_at(date, time, config_date: nil)
    args = config_date ? "'#{config_date}'" : '...args'
    script = <<~JS
      window.Date = class extends Date {
        constructor(...args) {
          if (args.length) { super(#{args}); } else { super('#{date}T#{time}'); }
        }
      };
    JS
    fake_date_scripts << cdp('Page.addScriptToEvaluateOnNewDocument', source: script)['identifier']
    visit("#{site_config['baseurl']}/")
  end

  def resize(width, height, mobile: false)
    cdp('Emulation.setDeviceMetricsOverride', width:, height:, deviceScaleFactor: 1, mobile:)
  end

  def edge(selector, side)
    page.evaluate_script("document.querySelector('#{selector}').getBoundingClientRect().#{side}")
  end

  it 'shows no banner through the last day' do
    visit_at(last_day, '23:59:00')
    expect(page).to have_no_css('.site-banner')
  end

  it 'says information may change until the first day of classes' do
    visit_at(first_day - 1, '23:59:00')
    expect(page).to have_css('.site-banner', count: 1, text: pre_semester_text)
  end

  it 'shows no banner from the first day' do
    visit_at(first_day, '00:01:00')
    expect(page).to have_no_css('.site-banner')
  end

  it 'says the site is archived after the last day' do
    visit_at(last_day + 1, '00:01:00')
    expect(page).to have_css('.site-banner', count: 1, text: archive_text)
  end

  it 'shows no banner when the configured date is invalid' do
    visit_at(last_day + 1, '12:00:00', config_date: 'T23:59:59.999')
    expect(page).to have_no_css('.site-banner')
  end

  context 'when class_archive_path is set in different ways' do
    # Render the banner with the given class_archive_path instead of the one in _config.yml.
    def archive_banner(archive_path)
      template = File.read(File.join(REPO_ROOT, '_includes/header_custom.html'))
      html = Liquid::Template.parse(template).render('site' => { 'class_archive_path' => archive_path })
      Capybara.string(html).find_by_id('archive-banner')
    end

    ['/', '/archive', 'https://c88c.org/archive', '//c88c.org/archive'].each do |path|
      it "links to #{path} as it is written" do
        expect(archive_banner(path)).to have_link('Find current offerings.', href: path)
      end
    end

    [nil, ''].each do |path|
      it "has no link when it is #{path.inspect}" do
        expect(archive_banner(path).native.inner_html.strip).to eq(archive_text)
      end
    end
  end

  context 'when on a laptop' do
    before do
      resize(1280, 500)
      visit_at(last_day + 1, '12:00:00')
    end

    it 'does not cover the sidebar button' do
      skip 'The button is turned off in _config.yml' if site_config['hide_sidebar_toggle']

      expect(edge('.sidebar-toggle', 'top')).to be >= edge('.site-banner', 'bottom')
    end

    it 'does not push the sidebar off the bottom of the screen' do
      expect(edge('.side-bar', 'bottom')).to be <= 500
    end

    it 'does not cover a part of the page that was linked to' do
      page.execute_script(<<~JS)
        document.documentElement.style.scrollBehavior = 'auto';
        document.getElementById('main-content').scrollIntoView();
      JS
      # Browsers scroll by whole pixels, so allow for rounding.
      expect(edge('#main-content', 'top')).to be >= edge('.site-banner', 'bottom') - 1
    end
  end

  context 'when on a phone' do
    before do
      resize(375, 800, mobile: true)
      visit_at(last_day + 1, '12:00:00')
    end

    it 'shows the banner' do
      expect(page).to have_css('.site-banner', text: archive_text)
    end

    it 'does not cover the top of the page' do
      expect(edge('.side-bar', 'top')).to be >= edge('.site-banner', 'bottom')
    end

    it 'gets out of the way of the search box' do
      skip 'Search is turned off in _config.yml' if site_config['search_enabled'] == false

      find_by_id('menu-button').click
      find_by_id('search-input').send_keys('syllabus')
      expect(page).to have_no_css('.site-banner')
    end
  end

  %w[light dark].each do |theme|
    it "is accessible before the semester in #{theme} mode" do
      visit_at(first_day - 1, '12:00:00')
      page.execute_script("jtd.setTheme('#{theme}')")
      expect(page).to be_axe_clean
        .according_to(:wcag2a, :wcag2aa, :wcag21a, :wcag21aa, :wcag22aa, :'best-practice', :section508)
    end

    context "when in #{theme} mode" do
      before do
        visit_at(last_day + 1, '12:00:00')
        page.execute_script("jtd.setTheme('#{theme}')")
      end

      it 'is accessible' do
        expect(page).to be_axe_clean
          .according_to(:wcag2a, :wcag2aa, :wcag21a, :wcag21aa, :wcag22aa, :'best-practice', :section508)
      end

      it 'keeps the link white when hovered' do
        skip 'There is no archive link in _config.yml' if site_config['class_archive_path'].to_s.empty?

        find('.site-banner-link').hover
        color = page.evaluate_script("getComputedStyle(document.querySelector('.site-banner-link:hover')).color")
        expect(color).to eq('rgb(255, 255, 255)')
      end
    end
  end
end
