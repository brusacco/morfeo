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

  it 'includes the whole end day when to is a bare date' do
    site = Site.create!(name: 'Test Site', url: 'https://example.test')
    Page.insert_all!(
      [
        {
          uid: 'date-page',
          name: 'Date Page',
          username: 'date-page',
          followers: 0,
          site_id: site.id,
          created_at: Time.current,
          updated_at: Time.current
        }
      ]
    )
    page = Page.find_by!(uid: 'date-page')
    post = FacebookEntry.create!(
      page: page,
      facebook_post_id: 'date-only-end-day',
      posted_at: Time.zone.parse('2026-12-02 23:30:00'),
      message: 'End-of-day post'
    )

    get '/api/v1/facebook_entries',
        params: { from: '2026-12-02', to: '2026-12-02' },
        headers: { 'Authorization' => 'Bearer test-editorial-token' },
        as: :json

    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)['data'].map { |entry| entry['id'] }).to include(post.id)
  end

  it 'returns JSON for unknown API routes' do
    get '/api/v1/nonexistent', headers: { 'Authorization' => 'Bearer test-editorial-token' }, as: :json

    expect(response).to have_http_status(:not_found)
    expect(response.media_type).to eq('application/json')
    expect(JSON.parse(response.body)).to eq('error' => 'not_found', 'message' => 'unknown route')
  end

  it 'publishes the OpenAPI document at /openapi.yaml' do
    get '/openapi.yaml'

    expect(response).to have_http_status(:ok)
    expect(response.media_type).to eq('text/yaml')
  end

  it 'returns page, profile and tag catalogs' do
    site = Site.create!(name: 'Catalog Site', url: 'https://catalog.example.test')
    Page.insert_all!(
      [
        {
          uid: 'catalog-page',
          name: 'Catalog Page',
          username: 'catalog-page',
          followers: 10,
          site_id: site.id,
          created_at: Time.current,
          updated_at: Time.current
        }
      ]
    )
    profile = TwitterProfile.create!(uid: 'profile-1', name: 'Test profile', username: 'testprofile')
    create(:tag, name: 'SIN')

    headers = { 'Authorization' => 'Bearer test-editorial-token' }
    get '/api/v1/facebook_pages', headers: headers, as: :json
    expect(response).to have_http_status(:ok)

    get '/api/v1/x_profiles', headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)['data'].first['uid']).to eq(profile.uid)

    get '/api/v1/tags', headers: headers, as: :json
    expect(response).to have_http_status(:ok)
    expect(JSON.parse(response.body)['data']).to include(hash_including('name' => 'SIN'))
  end

  it 'searches the tag catalog by canonical name or variations' do
    create(:tag, name: 'Santiago Pena', variations: 'Santi Pena, Santi')

    get '/api/v1/tags?q=Santi Pena', headers: { 'Authorization' => 'Bearer test-editorial-token' }, as: :json

    body = JSON.parse(response.body)
    expect(response).to have_http_status(:ok)
    expect(body['data']).to include(hash_including('name' => 'Santiago Pena'))
    expect(body['meta']['total']).to be >= 1
  end

  it 'rejects unknown query parameters on social collections and catalogs' do
    get '/api/v1/facebook_entries?q=abc', headers: { 'Authorization' => 'Bearer test-editorial-token' }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
    expect(JSON.parse(response.body)['error']).to eq('invalid_parameter')

    get '/api/v1/tags?name=Santiago', headers: { 'Authorization' => 'Bearer test-editorial-token' }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)

    get '/api/v1/facebook_pages?q=abc', headers: { 'Authorization' => 'Bearer test-editorial-token' }, as: :json
    expect(response).to have_http_status(:unprocessable_entity)
  end

  it 'matches social tag filters by canonical names or variations' do
    create(:tag, name: 'Santiago Pena', variations: 'Santi Pena, San Pe')

    get '/api/v1/x_entries',
        params: { tag: 'Santi Pena' },
        headers: { 'Authorization' => 'Bearer test-editorial-token' },
        as: :json
    expect(response).to have_http_status(:ok)
  end

  it 'paginates the tag catalog using page and per_page' do
    3.times { |index| create(:tag, name: "TEST#{index}") }

    get '/api/v1/tags?page=2&per_page=2', headers: { 'Authorization' => 'Bearer test-editorial-token' }, as: :json

    body = JSON.parse(response.body)
    expect(response).to have_http_status(:ok)
    expect(body['meta']).to include('page' => 2, 'per_page' => 2)
    expect(body['data'].length).to eq(1)
    expect(body['meta']).to include('page' => 2, 'per_page' => 2, 'count' => 1)
    expect(body['meta']['total']).to be >= 3
  end

  it 'includes total only for bounded Facebook collections' do
    get '/api/v1/facebook_entries', headers: { 'Authorization' => 'Bearer test-editorial-token' }, as: :json
    unbounded_meta = JSON.parse(response.body)['meta']
    expect(unbounded_meta).not_to have_key('total')

    get '/api/v1/facebook_entries',
        params: { from: '2026-12-02', to: '2026-12-02' },
        headers: { 'Authorization' => 'Bearer test-editorial-token' },
        as: :json
    bounded_meta = JSON.parse(response.body)['meta']
    expect(bounded_meta).to have_key('total')
  end

  it 'reports omitted Twitter metrics as null and reported zero as zero' do
    profile = TwitterProfile.create!(uid: 'profile-metrics', name: 'Metrics', username: 'metrics')
    omitted = TwitterPost.create!(
      twitter_profile: profile,
      tweet_id: 'omitted-metrics',
      posted_at: Time.zone.now,
      text: 'Omitted',
      payload: { 'legacy' => {} }
    )
    reported_zero = TwitterPost.create!(
      twitter_profile: profile,
      tweet_id: 'zero-metrics',
      posted_at: Time.zone.now,
      text: 'Zero',
      payload: { 'views' => { 'count' => '0' }, 'legacy' => { 'bookmark_count' => 0 } }
    )

    get '/api/v1/x_entries', headers: { 'Authorization' => 'Bearer test-editorial-token' }, as: :json

    data = JSON.parse(response.body)['data'].index_by { |post| post['id'] }
    expect(data[omitted.id]['stats']['views']).to be_nil
    expect(data[omitted.id]['stats']['bookmarks']).to be_nil
    expect(data[reported_zero.id]['stats']['views']).to eq(0)
    expect(data[reported_zero.id]['stats']['bookmarks']).to eq(0)
  end
end
