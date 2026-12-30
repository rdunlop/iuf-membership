# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Form errors', type: :system, js: true do
  it 'can be closed' do
    visit '/users/sign_up'
    click_button 'Sign up'
    expect(page).to have_text('prohibited this user from being saved')

    find('button[aria-label="Close"]').click

    expect(page).to have_no_text('prohibited this user from being saved')
  end
end
