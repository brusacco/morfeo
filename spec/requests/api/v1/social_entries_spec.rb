# frozen_string_literal: true

require 'rails_helper'

RSpec.describe 'Api::V1 social entries', type: :request do
  around do |example|
    original_token = ENV.fetch('MOOPIO_EDITORIAL_API_TOKEN', nil)
    ENV['MOOPIO_EDITORIAL_API_TOKEN'] = 'test-editorial-token'
    example.run
  ensure
    ENV['MOOPIO_EDITORIAL_API_TOKEN'] = original_token
  end

  it 'rejects Facebook entries without the editorial token' do
    get '/api/v1/facebook_entries', as: :json

    expect(response).to have_http_status(:unauthorized)
  end

  it 'accepts a Bearer token for Facebook entries' do
    get '/api/v1/facebook_entries', headers: { 'Authorization' => 'Bearer test-editorial-token' }, as: :json

    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)).to include('data', 'meta')
  end

  it 'accepts an X-API-Key token for X entries' do
    get '/api/v1/x_entries', headers: { 'X-API-Key' => 'test-editorial-token' }, as: :json

    expect(response).to have_http_status(:ok)
  end

  it 'also exposes Twitter posts at the canonical alias' do
    get '/api/v1/twitter_posts', headers: { 'X-API-Key' => 'test-editorial-token' }, as: :json

    expect(response).to have_http_status(:ok)
  end
end
