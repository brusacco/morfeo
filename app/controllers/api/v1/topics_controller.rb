# frozen_string_literal: true
# File: Topics Controller
#
# Defines the topics controller implementation.
#

# Api provides application behavior for this part of Morfeo.
#
module Api
  # V1 provides application behavior for this part of Morfeo.
  #
  module V1
    # TopicsController provides application behavior for this part of Morfeo.
    #
    class TopicsController < ApplicationController
      before_action :set_default_response_format

      # Performs popular behavior.
      #
      # @return [Object] operation result.
      def popular
        topic = Topic.find_by(name: params[:query])
        tags = topic.tags.pluck(:name)
        @entries = Entry.includes(:site).a_week_ago.tagged_with(tags, any: true).order(total_count: :desc).limit(25)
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
