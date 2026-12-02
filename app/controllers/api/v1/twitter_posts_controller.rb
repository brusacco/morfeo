# frozen_string_literal: true

module Api
  module V1
    class TwitterPostsController < ApplicationController
      include ApiTokenAuthenticatable

      before_action :authenticate_editorial_api_token!

      def index
        posts = TwitterPost.includes(:tags, :entry, twitter_profile: :site).recent
        posts = posts.where(posted_at: start_time..end_time) if params[:from].present? || params[:to].present?
        posts = posts.for_profile(params[:profile_uid]) if params[:profile_uid].present?
        posts = posts.tagged_with(params[:tag], any: true) if params[:tag].present?

        posts = posts.limit(per_page).offset(offset)
        render json: {
          data: posts.map { |post| twitter_post_json(post) },
          meta: pagination_meta(posts)
        }
      end

      def show
        post = TwitterPost.includes(:tags, :entry, twitter_profile: :site).find(params[:id])
        render json: { data: twitter_post_json(post) }
      rescue ActiveRecord::RecordNotFound
        render json: { error: 'not_found', message: 'X/Twitter post not found' }, status: :not_found
      end

      private

      def start_time
        params[:from].present? ? Time.zone.parse(params[:from]) : Time.zone.at(0)
      rescue ArgumentError
        Time.zone.at(0)
      end

      def end_time
        params[:to].present? ? Time.zone.parse(params[:to]) : Time.zone.now
      rescue ArgumentError
        Time.zone.now
      end

      def per_page
        [[strict_integer(params[:per_page], 25), 1].max, 100].min
      end

      def offset
        (current_page - 1) * per_page
      end

      def current_page
        [strict_integer(params[:page], 1), 1].max
      end

      def strict_integer(value, default)
        Integer(value, 10)
      rescue ArgumentError, TypeError
        default
      end

      def pagination_meta(posts)
        {
          page: current_page,
          per_page: per_page,
          count: posts.length
        }
      end

      def twitter_post_json(post)
        {
          id: post.id,
          tweet_id: post.tweet_id,
          permalink_url: post.permalink_url || post.tweet_url,
          text: post.text,
          posted_at: post.posted_at,
          fetched_at: post.fetched_at,
          language: post.lang,
          source: post.source,
          type: post.post_type,
          is_retweet: post.is_retweet,
          is_quote: post.is_quote,
          stats: {
            favorites: post.favorite_count,
            retweets: post.retweet_count,
            replies: post.reply_count,
            quotes: post.quote_count,
            views: post.views_count,
            bookmarks: post.bookmark_count,
            interactions: post.total_interactions
          },
          payload: post.payload,
          attributes: post.attributes,
          tags: post.tags.map(&:attributes),
          profile: post.twitter_profile.attributes.merge(
            site: post.twitter_profile.site&.attributes
          ),
          linked_entry: post.entry&.attributes
        }
      end
    end
  end
end
