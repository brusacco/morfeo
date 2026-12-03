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

  it 'returns normalized X counters from attributes and payload in list stats' do
    profile = TwitterProfile.create!(uid: 'profile-stats', name: 'Stats', username: 'stats')
    post = TwitterPost.create!(
      twitter_profile: profile,
      tweet_id: 'normalized-stats',
      posted_at: Time.zone.now,
      text: 'Stats',
      favorite_count: 11,
      retweet_count: 12,
      reply_count: 13,
      quote_count: 14,
      views_count: 15,
      bookmark_count: 16,
      payload: {
        'legacy' => {
          'favorite_count' => 11,
          'retweet_count' => 12,
          'reply_count' => 13,
          'quote_count' => 14,
          'bookmark_count' => 16
        },
        'views' => { 'count' => '15' }
      }
    )

    get '/api/v1/x_entries', headers: { 'Authorization' => 'Bearer test-editorial-token' }, as: :json

    stats = JSON.parse(response.body)['data'].find { |row| row['id'] == post.id }
                .fetch('stats')
    expect(stats).to include(
      'favorites' => 11,
      'retweets' => 12,
      'replies' => 13,
      'quotes' => 14,
      'views' => 15,
      'bookmarks' => 16,
      'interactions' => 50
    )
  end

  it 'returns 200 for an X listing when a payload string contains an astral Unicode escape' do
    profile = TwitterProfile.create!(uid: 'profile-astral', name: 'Astral', username: 'astral')
    payload = '{"legacy":{"favorite_count":11,"retweet_count":12,"reply_count":13,"quote_count":14},"text":"\\u{1FAE9}"}'
    post = TwitterPost.create!(
      twitter_profile: profile,
      tweet_id: 'astral-emoji',
      posted_at: Time.zone.now,
      text: 'Astral emoji 🫩',
      payload: payload,
      favorite_count: 11,
      retweet_count: 12,
      reply_count: 13,
      quote_count: 14
    )

    get '/api/v1/x_entries',
        params: { per_page: 100 },
        headers: { 'Authorization' => 'Bearer test-editorial-token' },
        as: :json

    expect(response).to have_http_status(:ok)
    row = JSON.parse(response.body)['data'].find { |item| item['id'] == post.id }
    expect(row).to include('stats' => include('favorites' => 11, 'retweets' => 12, 'replies' => 13, 'quotes' => 14))
  end

  it 'removes raw mirrors and site data from Facebook and X listings' do
    site = Site.create!(name: 'Compact Site', url: 'https://compact.example.test')
    page = Page.create!(site: site, uid: 'compact-page', name: 'Compact Page', username: 'compact', followers: 99)
    facebook_entry = FacebookEntry.create!(
      page: page,
      facebook_post_id: 'compact-facebook',
      posted_at: Time.zone.now,
      message: 'Facebook compact',
      attachments_raw: { 'raw' => 'kept-in-db' },
      payload: { 'raw' => 'facebook-payload' }
    )
    profile = TwitterProfile.create!(
      uid: 'compact-profile',
      name: 'Compact Profile',
      username: 'compact-profile',
      followers: 88,
      verified: true,
      site: site
    )
    twitter_post = TwitterPost.create!(
      twitter_profile: profile,
      tweet_id: 'compact-x',
      posted_at: Time.zone.now,
      text: 'X compact',
      payload: { 'raw' => 'x-payload', 'legacy' => {} }
    )

    headers = { 'Authorization' => 'Bearer test-editorial-token' }
    get '/api/v1/facebook_entries', headers: headers, as: :json
    facebook_row = JSON.parse(response.body)['data'].find { |row| row['id'] == facebook_entry.id }
    expect(facebook_row).not_to have_key('payload')
    expect(facebook_row).not_to have_key('attributes')
    expect(facebook_row['attachment']).not_to have_key('raw')
    expect(facebook_row['page'].keys).to contain_exactly('id', 'uid', 'name', 'username', 'followers')

    get '/api/v1/x_entries', headers: headers, as: :json
    x_row = JSON.parse(response.body)['data'].find { |row| row['id'] == twitter_post.id }
    expect(x_row).not_to have_key('payload')
    expect(x_row).not_to have_key('attributes')
    expect(x_row['profile'].keys).to contain_exactly('id', 'uid', 'name', 'username', 'followers', 'verified')
  end

  it 'keeps complete raw mirrors available through Facebook and X show endpoints' do
    site = Site.create!(name: 'Show Site', url: 'https://show.example.test')
    page = Page.create!(site: site, uid: 'show-page', name: 'Show Page', username: 'show', followers: 50)
    facebook_entry = FacebookEntry.create!(
      page: page,
      facebook_post_id: 'show-facebook',
      posted_at: Time.zone.now,
      message: 'Facebook show',
      attachments_raw: { 'raw' => 'facebook-attachment' },
      payload: { 'raw' => 'facebook-payload' }
    )
    profile = TwitterProfile.create!(uid: 'show-profile', name: 'Show Profile', username: 'show-profile', site: site)
    twitter_post = TwitterPost.create!(
      twitter_profile: profile,
      tweet_id: 'show-x',
      posted_at: Time.zone.now,
      text: 'X show',
      payload: { 'raw' => 'x-payload', 'legacy' => {} }
    )

    headers = { 'Authorization' => 'Bearer test-editorial-token' }
    get "/api/v1/facebook_entries/#{facebook_entry.id}", headers: headers, as: :json
    facebook_row = JSON.parse(response.body).fetch('data')
    expect(facebook_row['payload']).to eq('raw' => 'facebook-payload')
    expect(facebook_row['attributes']).to be_a(Hash)
    expect(facebook_row['attachment']['raw']).to eq('raw' => 'facebook-attachment')

    get "/api/v1/x_entries/#{twitter_post.id}", headers: headers, as: :json
    x_row = JSON.parse(response.body).fetch('data')
    expect(x_row['payload']).to eq('raw' => 'x-payload', 'legacy' => {})
    expect(x_row['attributes']).to be_a(Hash)
  end
end
