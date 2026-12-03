# frozen_string_literal: true

# File: Twitter Posts Controller
#
# Defines the twitter posts controller implementation.
#

# Api provides application behavior for this part of Morfeo.
#
module Api
  # V1 provides application behavior for this part of Morfeo.
  #
  module V1
    # TwitterPostsController provides application behavior for this part of Morfeo.
    #
    class TwitterPostsController < ApplicationController
      include ApiTokenAuthenticatable

      before_action :authenticate_editorial_api_token!
      before_action :validate_collection_parameters

      # Performs index behavior.
      #
      # @return [Object] operation result.
      def index
        posts = TwitterPost.includes(:tags, :entry, twitter_profile: :site).recent
        posts = posts.where(posted_at: start_time..end_time) if params[:from].present? || params[:to].present?
        posts = posts.for_profile(params[:profile_uid]) if params[:profile_uid].present?
        if params[:tag].present?
          canonical_tag = canonical_tag_name(params[:tag])
          posts = canonical_tag.present? ? posts.tagged_with(canonical_tag, any: true) : posts.none
        end

        bounded_total = posts.count(:id) if params[:from].present? || params[:to].present?
        posts = posts.limit(per_page).offset(offset)
        meta = pagination_meta(posts)
        meta[:total] = bounded_total if bounded_total
        render json: { data: posts.map { |post| twitter_post_json(post, compact: true) }, meta: meta }
      end

      # Performs show behavior.
      #
      # @return [Object] operation result.
      def show
        post = TwitterPost.includes(:tags, :entry, twitter_profile: :site).find(params[:id])
        render json: { data: twitter_post_json(post) }
      rescue ActiveRecord::RecordNotFound
        render json: { error: 'not_found', message: 'X/Twitter post not found' }, status: :not_found
      end

      private

      # Performs validate collection parameters behavior.
      #
      # @return [Object] operation result.
      def validate_collection_parameters
        reject_unknown_api_parameters!(:page, :per_page, :from, :to, :profile_uid, :tag)
      end

      # Performs per page behavior.
      #
      # @return [Object] operation result.
      def per_page
        [[strict_integer(params[:per_page], 25), 1].max, 100].min
      end

      # Performs offset behavior.
      #
      # @return [Object] operation result.
      def offset
        (current_page - 1) * per_page
      end

      # Performs current page behavior.
      #
      # @return [Object] operation result.
      def current_page
        [strict_integer(params[:page], 1), 1].max
      end

      # Performs strict integer behavior.
      #
      # @param value [Object] argument supplied to the operation.
      # @param default [Object] argument supplied to the operation.
      # @return [Object] operation result.
      def strict_integer(value, default)
        Integer(value, 10)
      rescue ArgumentError, TypeError
        default
      end

      # Performs pagination meta behavior.
      #
      # @param posts [Object] argument supplied to the operation.
      # @return [Object] operation result.
      def pagination_meta(posts)
        {
          page: current_page,
          per_page: per_page,
          count: posts.length
        }
      end

      # Performs provider metric behavior.
      #
      # @param payload [Object] argument supplied to the operation.
      # @param path [Object] argument supplied to the operation.
      # @return [Object] operation result.
      def provider_metric(payload, path)
        return unless payload.is_a?(Hash)

        strict_provider_integer(payload.dig(*path))
      end

      # Performs provider legacy metric behavior.
      #
      # @param payload [Object] argument supplied to the operation.
      # @param key [Object] argument supplied to the operation.
      # @return [Object] operation result.
      def provider_legacy_metric(payload, key)
        return unless payload.is_a?(Hash)

        strict_provider_integer(payload.dig('legacy', key))
      end

      # Performs strict provider integer behavior.
      #
      # @param value [Object] argument supplied to the operation.
      # @return [Object] operation result.
      def strict_provider_integer(value)
        return if value.nil?

        Integer(value)
      rescue ArgumentError, TypeError
        nil
      end

      # Performs twitter post json behavior.
      #
      # @param post [Object] argument supplied to the operation.
      # @return [Object] operation result.
      def twitter_post_json(post, compact: false)
        json = {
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
          stats: begin
            normalized_metrics = post.normalized_metrics
            normalized_metrics.merge(
              interactions: normalized_metrics.values_at(:favorites, :retweets, :replies, :quotes).compact.sum
            )
          end,
          tags: post.tags.map(&:attributes),
          profile: compact ? compact_twitter_profile(post.twitter_profile) : post.twitter_profile.attributes.merge(site: post.twitter_profile.site&.attributes),
          linked_entry: post.entry&.attributes
        }
        json[:payload] = post.payload unless compact
        json[:attributes] = post.attributes unless compact
        json
      end

      # Performs compact twitter profile behavior.
      #
      # @param profile [Object] argument supplied to the operation.
      # @return [Object] operation result.
      def compact_twitter_profile(profile)
        {
          id: profile.id,
          uid: profile.uid,
          name: profile.name,
          username: profile.username,
          followers: profile.followers,
          verified: profile.verified
        }
      end
    end
  end
end
