# frozen_string_literal: true

# File: Facebook Entries Controller
#
# Defines the facebook entries controller implementation.
#

# Api provides application behavior for this part of Morfeo.
#
module Api
  # V1 provides application behavior for this part of Morfeo.
  #
  module V1
    # FacebookEntriesController provides application behavior for this part of Morfeo.
    #
    class FacebookEntriesController < ApplicationController
      include ApiTokenAuthenticatable

      before_action :authenticate_editorial_api_token!
      before_action :validate_collection_parameters

      # Performs index behavior.
      #
      # @return [Object] operation result.
      def index
        entries = FacebookEntry.includes(:tags, :entry, page: :site).recent
        entries = entries.where(posted_at: start_time..end_time) if params[:from].present? || params[:to].present?
        entries = entries.for_page(params[:page_uid]) if params[:page_uid].present?
        if params[:tag].present?
          canonical_tag = canonical_tag_name(params[:tag])
          entries = canonical_tag.present? ? entries.tagged_with(canonical_tag, any: true) : entries.none
        end

        bounded_total = entries.count(:id) if params[:from].present? || params[:to].present?
        entries = entries.limit(per_page).offset(offset)
        meta = pagination_meta(entries)
        meta[:total] = bounded_total if bounded_total
        render json: { data: entries.map { |entry| facebook_entry_json(entry, compact: true) }, meta: meta }
      end

      # Performs show behavior.
      #
      # @return [Object] operation result.
      def show
        entry = FacebookEntry.includes(:tags, :entry, page: :site).find(params[:id])
        render json: { data: facebook_entry_json(entry) }
      rescue ActiveRecord::RecordNotFound
        render json: { error: 'not_found', message: 'Facebook entry not found' }, status: :not_found
      end

      private

      # Performs validate collection parameters behavior.
      #
      # @return [Object] operation result.
      def validate_collection_parameters
        reject_unknown_api_parameters!(:page, :per_page, :from, :to, :page_uid, :tag)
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
      # @param entries [Object] argument supplied to the operation.
      # @return [Object] operation result.
      def pagination_meta(entries)
        {
          page: current_page,
          per_page: per_page,
          count: entries.length
        }
      end

      # Performs facebook entry json behavior.
      #
      # @param entry [Object] argument supplied to the operation.
      # @return [Object] operation result.
      def facebook_entry_json(entry, compact: false)
        json = {
          id: entry.id,
          facebook_post_id: entry.facebook_post_id,
          permalink_url: entry.permalink_url,
          message: entry.message,
          posted_at: entry.posted_at,
          fetched_at: entry.fetched_at,
          attachment: {
            type: entry.attachment_type,
            title: entry.attachment_title,
            description: entry.attachment_description,
            url: entry.attachment_url,
            target_url: entry.attachment_target_url,
            media_src: entry.attachment_media_src,
            media_width: entry.attachment_media_width,
            media_height: entry.attachment_media_height
          }.tap do |attachment|
            attachment[:raw] = entry.attachments_raw unless compact
          end,
          stats: {
            reactions: entry.reactions_total_count,
            reactions_like: entry.reactions_like_count,
            reactions_love: entry.reactions_love_count,
            reactions_wow: entry.reactions_wow_count,
            reactions_haha: entry.reactions_haha_count,
            reactions_sad: entry.reactions_sad_count,
            reactions_angry: entry.reactions_angry_count,
            reactions_thankful: entry.reactions_thankful_count,
            comments: entry.comments_count,
            shares: entry.share_count,
            views: entry.views_count,
            total_interactions: entry.total_interactions
          },
          sentiment: {
            score: entry.sentiment_score,
            label: entry.sentiment_label,
            positive_pct: entry.sentiment_positive_pct,
            negative_pct: entry.sentiment_negative_pct,
            neutral_pct: entry.sentiment_neutral_pct,
            controversy_index: entry.controversy_index,
            emotional_intensity: entry.emotional_intensity
          },
          tags: entry.tags.map(&:attributes),
          page: compact ? compact_facebook_page(entry.page) : entry.page.attributes.merge(site: entry.page.site&.attributes),
          linked_entry: entry.entry&.attributes
        }
        json[:payload] = entry.payload unless compact
        json[:attributes] = entry.attributes unless compact
        json
      end

      # Performs compact facebook page behavior.
      #
      # @param page [Object] argument supplied to the operation.
      # @return [Object] operation result.
      def compact_facebook_page(page)
        {
          id: page.id,
          uid: page.uid,
          name: page.name,
          username: page.username,
          followers: page.followers
        }
      end
    end
  end
end
