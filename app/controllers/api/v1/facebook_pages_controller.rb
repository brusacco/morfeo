# frozen_string_literal: true

module Api
  module V1
    class FacebookPagesController < ApplicationController
      include ApiTokenAuthenticatable

      before_action :authenticate_editorial_api_token!

      def index
        pages = Page.includes(:facebook_entries).order(:name)
        render json: { data: pages.map { |page| page_json(page) }, meta: { count: pages.length } }
      end

      private

      def page_json(page)
        last_post = page.facebook_entries.maximum(:posted_at)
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
