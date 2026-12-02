# frozen_string_literal: true

module Api
  module V1
    class FacebookPagesController < ApplicationController
      include ApiTokenAuthenticatable

      before_action :authenticate_editorial_api_token!
      before_action :validate_catalog_parameters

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

      def validate_catalog_parameters
        reject_unknown_api_parameters!
      end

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
