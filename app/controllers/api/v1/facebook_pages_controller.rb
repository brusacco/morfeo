# frozen_string_literal: true
# File: Facebook Pages Controller
#
# Defines the facebook pages controller implementation.
#

# Api provides application behavior for this part of Morfeo.
#
module Api
  # V1 provides application behavior for this part of Morfeo.
  #
  module V1
    # FacebookPagesController provides application behavior for this part of Morfeo.
    #
    class FacebookPagesController < ApplicationController
      include ApiTokenAuthenticatable

      before_action :authenticate_editorial_api_token!
      before_action :validate_catalog_parameters

      # Performs index behavior.
      #
      # @return [Object] operation result.
      def index
        data =
          Rails.cache.fetch('api:v1:facebook_pages:v1', expires_in: 10.minutes, race_condition_ttl: 1.minute) do
            last_posts = FacebookEntry.group(:page_id).maximum(:posted_at)
            Page.order(:name).map do |page|
              page_json(page, last_posts[page.id])
            end
          end

        render json: { data: data, meta: { count: data.length } }
      end

      private

      # Performs validate catalog parameters behavior.
      #
      # @return [Object] operation result.
      def validate_catalog_parameters
        reject_unknown_api_parameters!
      end

      # Performs page json behavior.
      #
      # @param page [Object] argument supplied to the operation.
      # @param last_post [Object] argument supplied to the operation.
      # @return [Object] operation result.
      def page_json(page, last_post)
        {
          uid: page.uid,
          name: page.name,
          username: page.username,
          followers: page.followers,
          last_post_at: last_post
        }
      end
    end
  end
end
