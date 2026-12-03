# frozen_string_literal: true
# File: Get Posts Data Auth
#
# Defines the get posts data auth implementation.
#

require 'httparty'
require 'json'
require 'cgi'

# TwitterServices provides application behavior for this part of Morfeo.
#
module TwitterServices
  # TwitterServices::GetPostsDataAuth
  #
  # This service fetches tweets using authenticated Twitter session credentials.
  # Unlike the guest token approach, this uses OAuth session tokens from a logged-in user.
  #
  # RATE LIMIT HANDLING:
  # - Automatically rotates between multiple Twitter accounts when rate limits are hit
  # - Uses TwitterServices::AccountManager for credential management
  # - Detects HTTP 429 errors and Twitter API error codes (88, 326)
  # - Implements 15-minute cooldown periods per account
  # - Seamlessly switches to backup account during cooldown
  #
  # IMPORTANT NOTES:
  # - This requires valid session cookies (auth_token, ct0) from a logged-in Twitter account
  # - These tokens expire and must be refreshed/rotated frequently
  # - This approach is UNSTABLE and NOT officially supported by Twitter's API
  # - Use at your own risk - Twitter may block or ban accounts using this method
  # - Cookies can be obtained from browser DevTools while logged into Twitter
  #
  # Required ENV variables:
  # Primary Account:
  #   - TWITTER_AUTH_TOKEN: The auth_token cookie value from a logged-in session
  #   - TWITTER_CT0_TOKEN: The ct0 (CSRF token) cookie value
  # Secondary Account (for rotation):
  #   - TWITTER_AUTH_TOKEN2: The auth_token cookie value from second account
  #   - TWITTER_CT0_TOKEN2: The ct0 token from second account
  # Tertiary Account (optional):
  #   - TWITTER_AUTH_TOKEN3: The auth_token cookie value from third account
  #   - TWITTER_CT0_TOKEN3: The ct0 token from third account
  # Fourth Account (optional):
  #   - TWITTER_AUTH_TOKEN4: The auth_token cookie value from fourth account
  #   - TWITTER_CT0_TOKEN4: The ct0 token from fourth account
  # Fifth Account (optional):
  #   - TWITTER_AUTH_TOKEN5: The auth_token cookie value from fifth account
  #   - TWITTER_CT0_TOKEN5: The ct0 token from fifth account
  # Other:
  #   - TWITTER_BEARER_TOKEN: The bearer token (can be the same as guest approach)
  #   - SCRAPE_DO_TOKEN: (Optional) Token for scrape.do proxy service
  #
  # Example usage:
  #   result = TwitterServices::GetPostsDataAuth.call('123456789')
  #   if result.success?
  #     tweets_data = result.data
  #   end
  #
  class GetPostsDataAuth < ApplicationService
    include HTTParty

    base_uri 'https://twitter.com/i/api'

    # Performs initialize behavior.
    #
    # @param user_id [Object] argument supplied to the operation.
    # @param max_requests: 3 [Object] argument supplied to the operation.
    # @param use_proxy: false [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def initialize(user_id, max_requests: 3, use_proxy: false)
      @user_id = user_id
      @max_requests = max_requests # Number of paginated requests (each returns ~20 tweets)
      @use_proxy = use_proxy || ENV['USE_SCRAPE_DO_PROXY'] == 'true'
      @scrape_do_token = ENV['SCRAPE_DO_TOKEN'] || 'ed138ed418924138923ced2b81e04d53'
      @bearer_token = ENV['TWITTER_BEARER_TOKEN'] || 'AAAAAAAAAAAAAAAAAAAAANRILgAAAAAAnNwIzUejRCOuH5E6I8xnZz4puTs=1Zv7ttfk8LF81IUq16cHjhLTvJu4FA33AGWWjCpTnA'
      @account_manager = TwitterServices::AccountManager.new
      
      # Get initial credentials from account manager
      credentials = @account_manager.get_active_credentials
      @auth_token = credentials[:auth_token]
      @ct0_token = credentials[:ct0_token]
      @current_account_index = credentials[:account_index]
    end

    # Performs call behavior.
    #
    # @return [Object] operation result.
    def call
      # Validate required tokens
      if @auth_token.blank? || @ct0_token.blank?
        return handle_error('Missing required authentication tokens (TWITTER_AUTH_TOKEN or TWITTER_CT0_TOKEN)')
      end

      all_data = []
      cursor = nil
      request_count = 0

      loop do
        # Retry logic for timeouts with automatic account rotation
        max_retries = 2
        retry_count = 0
        response = nil
        should_retry_request = false

        begin
          response =
            if @use_proxy
              make_proxy_request(cursor)
            else
              make_direct_request(cursor)
            end
        rescue Net::ReadTimeout, Net::OpenTimeout => e
          retry_count += 1
          
          if retry_count <= max_retries
            Rails.logger.warn("[TwitterServices::GetPostsDataAuth] Timeout (attempt #{retry_count}/#{max_retries}), retrying...")
            sleep(retry_count * 5)
            retry
          else
            # Timeout could indicate rate limiting, mark account and try to rotate
            @account_manager.mark_rate_limited(@current_account_index, "Timeout after #{max_retries} retries")
            return handle_error("Request timeout after #{max_retries} retries: #{e.message}")
          end
        end

        data = JSON.parse(response.body)

        unless response.success?
          error_message = data['errors']&.map { |err| err['message'] }&.join(', ') || 'Unknown error'
          
          # Check if this is a rate limit error
          if TwitterServices::AccountManager.rate_limit_error?(error_message) || response.code == 429
            Rails.logger.error("[TwitterServices::GetPostsDataAuth] Rate limit detected: #{error_message}")
            @account_manager.mark_rate_limited(@current_account_index, error_message)
            
            # Try to rotate to another account
            new_credentials = @account_manager.get_active_credentials
            if new_credentials[:account_index] != @current_account_index
              Rails.logger.info("[TwitterServices::GetPostsDataAuth] Rotating to #{new_credentials[:name]}")
              @auth_token = new_credentials[:auth_token]
              @ct0_token = new_credentials[:ct0_token]
              @current_account_index = new_credentials[:account_index]
              
              # Set flag to retry this request with the new account
              sleep(2) # Brief pause before retry
              should_retry_request = true
            end
          end
          
          # If we're retrying with a new account, restart this loop iteration
          next if should_retry_request
          
          return handle_error("API Error: #{error_message}")
        end

        all_data << data
        request_count += 1

        # Extract cursor for next page
        cursor = extract_cursor(data)

        # Stop if no more pages or reached max requests
        break if cursor.nil? || request_count >= @max_requests

        # Random delay between 5-15 seconds to avoid rate limiting
        delay = rand(5..15)
        sleep(delay)
      end

      handle_success(all_data)
    rescue JSON::ParserError => e
      handle_error("JSON parsing failed: #{e.message}")
    rescue StandardError => e
      # Check if this is a rate limit error
      if TwitterServices::AccountManager.rate_limit_error?(e.message)
        @account_manager.mark_rate_limited(@current_account_index, e.message)
      end
      handle_error("Request failed: #{e.message}")
    end

    private

    # Performs make direct request behavior.
    #
    # @param cursor [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def make_direct_request(cursor)
      self.class.get(
        '/graphql/E8Wq-_jFSaU7hxVcuOPR9g/UserTweets',
        headers: auth_headers,
        timeout: 60, # 60 second timeout for direct requests
        query: {
          variables: variables(cursor).to_json,
          features: features.to_json,
          fieldToggles: { withArticlePlainText: false }.to_json
        }
      )
    end

    # Performs make proxy request behavior.
    #
    # @param cursor [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def make_proxy_request(cursor)
      # Build the full Twitter API URL
      base_url = 'https://twitter.com/i/api/graphql/E8Wq-_jFSaU7hxVcuOPR9g/UserTweets'
      params = {
        variables: variables(cursor).to_json,
        features: features.to_json,
        fieldToggles: { withArticlePlainText: false }.to_json
      }

      # Build URL with query parameters
      query_string = URI.encode_www_form(params)
      twitter_url = "#{base_url}?#{query_string}"

      # Scrape.do API Mode URL with customHeaders=true
      proxy_url = "https://api.scrape.do/?token=#{@scrape_do_token}&url=#{CGI.escape(twitter_url)}&customHeaders=true"

      # Pass auth headers directly - scrape.do will forward them to Twitter
      # Increase timeout to 90 seconds for proxy requests (they take longer)
      HTTParty.get(proxy_url, timeout: 90, headers: auth_headers)
    end

    # Performs auth headers behavior.
    #
    # @return [Object] operation result.
    def auth_headers
      {
        'Authorization' => "Bearer #{@bearer_token}",
        'x-csrf-token' => @ct0_token,
        'Cookie' => "auth_token=#{@auth_token}; ct0=#{@ct0_token}",
        'Content-Type' => 'application/json',
        'User-Agent' => 'Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36',
        'x-twitter-active-user' => 'yes',
        'x-twitter-client-language' => 'en'
      }
    end

    # Performs variables behavior.
    #
    # @param cursor [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def variables(cursor = nil)
      vars = {
        userId: @user_id,
        count: 100,
        includePromotedContent: false,
        withQuickPromoteEligibilityTweetFields: true,
        withVoice: true,
        withV2Timeline: true
      }

      vars[:cursor] = cursor if cursor.present?
      vars
    end

    # Performs extract cursor behavior.
    #
    # @param data [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def extract_cursor(data)
      # Navigate through the response to find the bottom cursor
      # Try the newer timeline_v2 structure first
      instructions = data.dig('data', 'user', 'result', 'timeline_v2', 'timeline', 'instructions')

      # Fall back to older timeline structure
      instructions ||= data.dig('data', 'user', 'result', 'timeline', 'timeline', 'instructions')

      return unless instructions

      instructions.each do |instruction|
        # If we hit a terminate instruction, there are no more pages
        return nil if instruction['type'] == 'TimelineTerminateTimeline'

        next unless instruction['type'] == 'TimelineAddEntries'

        entries = instruction['entries']
        next unless entries

        # Look for the cursor entry at the bottom
        cursor_entry = entries.find { |entry| entry['entryId']&.start_with?('cursor-bottom') }
        next unless cursor_entry

        return cursor_entry.dig('content', 'value')
      end

      nil
    end

    # Performs features behavior.
    #
    # @return [Object] operation result.
    def features
      {
        rweb_video_screen_enabled: false,
        payments_enabled: false,
        rweb_xchat_enabled: false,
        profile_label_improvements_pcf_label_in_post_enabled: true,
        rweb_tipjar_consumption_enabled: true,
        verified_phone_label_enabled: false,
        creator_subscriptions_tweet_preview_api_enabled: true,
        responsive_web_graphql_timeline_navigation_enabled: true,
        responsive_web_graphql_skip_user_profile_image_extensions_enabled: false,
        premium_content_api_read_enabled: false,
        communities_web_enable_tweet_community_results_fetch: true,
        c9s_tweet_anatomy_moderator_badge_enabled: true,
        responsive_web_grok_analyze_button_fetch_trends_enabled: false,
        responsive_web_grok_analyze_post_followups_enabled: false,
        responsive_web_jetfuel_frame: true,
        responsive_web_grok_share_attachment_enabled: true,
        articles_preview_enabled: true,
        responsive_web_edit_tweet_api_enabled: true,
        graphql_is_translatable_rweb_tweet_is_translatable_enabled: true,
        view_counts_everywhere_api_enabled: true,
        longform_notetweets_consumption_enabled: true,
        responsive_web_twitter_article_tweet_consumption_enabled: true,
        tweet_awards_web_tipping_enabled: false,
        responsive_web_grok_show_grok_translated_post: false,
        responsive_web_grok_analysis_button_from_backend: false,
        creator_subscriptions_quote_tweet_preview_enabled: false,
        freedom_of_speech_not_reach_fetch_enabled: true,
        standardized_nudges_misinfo: true,
        tweet_with_visibility_results_prefer_gql_limited_actions_policy_enabled: true,
        longform_notetweets_rich_text_read_enabled: true,
        longform_notetweets_inline_media_enabled: true,
        responsive_web_grok_image_annotation_enabled: true,
        responsive_web_grok_imagine_annotation_enabled: true,
        responsive_web_grok_community_note_auto_translation_is_enabled: false,
        responsive_web_enhance_cards_enabled: false
      }
    end
  end
end
