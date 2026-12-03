# frozen_string_literal: true
# File: Tags Controller
#
# Defines the tags controller implementation.
#

# Api provides application behavior for this part of Morfeo.
#
module Api
  # V1 provides application behavior for this part of Morfeo.
  #
  module V1
    # TagsController provides application behavior for this part of Morfeo.
    #
    class TagsController < ApplicationController
      include ApiTokenAuthenticatable

      before_action :set_default_response_format

      # Performs index behavior.
      #
      # @return [Object] operation result.
      def index
        authenticate_editorial_api_token!
        return if performed?

        reject_unknown_api_parameters!(:page, :per_page, :q)
        return if performed?

        scope = Tag.order(:name)
        if params[:q].present?
          term = "%#{params[:q].strip.downcase}%"
          scope = scope.where('LOWER(name) LIKE :term OR LOWER(variations) LIKE :term', term: term)
        end

        total = scope.count
        tags = scope.limit(per_page).offset(offset)
        render json: {
          data: tags.map do |tag|
            { name: tag.name, variations: tag.variations, entries_count: tag.taggings_count }
          end,
          meta: {
            page: current_page,
            per_page: per_page,
            count: tags.length,
            total: total
          }
        }
      end

      # Performs popular behavior.
      #
      # @return [Object] operation result.
      def popular
        entries = Entry.where(total_count: 1..).a_day_ago.order(total_count: :desc).limit(50)
        @tags = entries.tag_counts_on(:tags).order('count desc')
      end

      # Performs latest behavior.
      #
      # @return [Object] operation result.
      def latest
        entries = Entry.order(published_at: :desc).limit(50)
        @tags = entries.tag_counts_on(:tags).order('count desc')
      end

      # Performs search behavior.
      #
      # @return [Object] operation result.
      def search
        if ENV['USE_DIRECT_ENTRY_TOPICS'] == 'true'
          # NEW: Direct database query (no Elasticsearch required)
          @tags = Tag.where('name LIKE ?', "%#{params[:q]}%").order('taggings_count DESC')
        else
          # OLD: Elasticsearch
          @tags = Tag.search(params[:q]).order('count desc')
        end
      end

      private

      # Performs set default response format behavior.
      #
      # @return [Object] operation result.
      def set_default_response_format
        request.format = :json
      end
    end
  end
end
