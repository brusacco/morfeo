# frozen_string_literal: true

module Api
  module V1
    class XProfilesController < ApplicationController
      include ApiTokenAuthenticatable

      before_action :authenticate_editorial_api_token!

      def index
        profiles = TwitterProfile.includes(:twitter_posts).order(:name)
        render json: { data: profiles.map { |profile| profile_json(profile) }, meta: { count: profiles.length } }
      end

      private

      def profile_json(profile)
        last_post = profile.twitter_posts.maximum(:posted_at)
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
