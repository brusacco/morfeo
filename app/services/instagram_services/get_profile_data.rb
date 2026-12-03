# frozen_string_literal: true
# File: Get Profile Data
#
# Defines the get profile data implementation.
#

require 'httparty'
require 'json'

# InstagramServices provides application behavior for this part of Morfeo.
#
module InstagramServices
  # Service to fetch Instagram profile data from Influencers API
  # Uses the profile endpoint to get basic profile information
  class GetProfileData < ApplicationService
    include HTTParty

    base_uri 'https://www.influencers.com.py/api/v1'

    # Performs initialize behavior.
    #
    # @param username [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def initialize(username)
      @username = username
      @token = ENV['INFLUENCERS_TOKEN']
    end

    # Performs call behavior.
    #
    # @return [Object] operation result.
    def call
      return handle_error('Missing INFLUENCERS_TOKEN') if @token.blank?
      return handle_error('Missing username') if @username.blank?

      response = self.class.get(
        "/profiles/#{@username}",
        query: { token: @token },
        headers: { 'Content-Type' => 'application/json' },
        timeout: 30
      )

      if response.success?
        data = JSON.parse(response.body)
        handle_success(data)
      else
        handle_error("API Error: #{response.code} - #{response.message}")
      end
    rescue JSON::ParserError => e
      handle_error("JSON parsing error: #{e.message}")
    rescue HTTParty::Error => e
      handle_error("HTTP error: #{e.message}")
    rescue StandardError => e
      handle_error("Unexpected error: #{e.message}")
    end
  end
end

