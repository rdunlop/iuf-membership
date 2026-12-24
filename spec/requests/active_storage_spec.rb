# frozen_string_literal: true

require 'rails_helper'

# The app stores no uploads, so the routes Active Storage adds must stay off.
RSpec.describe 'Active Storage', type: :request do
  describe 'POST /rails/active_storage/direct_uploads' do
    let(:blob) { { filename: 'p.png', content_type: 'image/png', byte_size: 5, checksum: 'XUFAKrxLKna5cZ2REBfFkg==' } }

    it 'returns 404' do
      post '/rails/active_storage/direct_uploads', params: { blob: blob }, as: :json

      expect(response).to have_http_status(:not_found)
    end
  end
end
