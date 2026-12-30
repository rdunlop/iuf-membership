# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Mobile menu', type: :system, js: true do
  before { page.current_window.resize_to(390, 844) }

  it 'opens and closes' do
    visit '/'
    expect(page).to have_no_link('Sign In')

    find('button[aria-label="Toggle navigation"]').click
    expect(page).to have_link('Sign In')
    expect(page).to have_css('.navbar-toggler[aria-expanded="true"]')

    find('button[aria-label="Toggle navigation"]').click
    expect(page).to have_no_link('Sign In')
    expect(page).to have_css('.navbar-toggler[aria-expanded="false"]')
  end
end
