# frozen_string_literal: true

module Api
  module V1
    class XProfilesController < ApplicationController
      include ApiTokenAuthenticatable

      before_action :authenticate_editorial_api_token!
      before_action :validate_catalog_parameters

      def index
        data =
          Rails.cache.fetch('api:v1:x_profiles:v1', expires_in: 10.minutes, race_condition_ttl: 1.minute) do
            last_posts = TwitterPost.group(:twitter_profile_id).maximum(:posted_at)
            TwitterProfile.order(:name).map do |profile|
              profile_json(profile, last_posts[profile.id])
            end
          end

        render json: { data: data, meta: { count: data.length } }
      end

      private

      def validate_catalog_parameters
        reject_unknown_api_parameters!
      end

      def profile_json(profile, last_post)
        {
          uid: profile.uid,
          name: profile.name,
          username: profile.username,
          followers: profile.followers,
          last_post_at: last_post
        }
      end
    end
  end
end
