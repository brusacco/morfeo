# frozen_string_literal: true
# File: Extract Basic Info
#
# Defines the extract basic info implementation.
#

# WebExtractorServices provides application behavior for this part of Morfeo.
#
module WebExtractorServices
  # ExtractBasicInfo provides application behavior for this part of Morfeo.
  #
  class ExtractBasicInfo < ApplicationService
    # Performs initialize behavior.
    #
    # @param doc [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def initialize(doc)
      @doc = doc
    end

    #-------------------------------------------------------------
    # Performs call behavior.
    #
    # @return [Object] operation result.
    def call
      title = extract_title.truncate(250)
      description = extract_description
      image_url = extract_image_url

      result = { title: title, description: description, image_url: image_url }
      handle_success(result)
    end

    #-------------------------------------------------------------
    # Extract title from pages
    #-------------------------------------------------------------
    # Performs extract title behavior.
    #
    # @return [Object] operation result.
    def extract_title
      if @doc.at('meta[property="og:title"]')
        title = @doc.at('meta[property="og:title"]')[:content]
      elsif @doc.title && title.blank?
        title = @doc.title
      else
        title = ''
      end
      title
    end

    #-------------------------------------------------------------
    # Extract description from pages
    #-------------------------------------------------------------
    # Performs extract description behavior.
    #
    # @return [Object] operation result.
    def extract_description
      if @doc.at('meta[property="og:description"]')
        description = @doc.at('meta[property="og:description"]')[:content]&.strip
      elsif @doc.at('meta[name="description"]')
        description = @doc.at('meta[name="description"]')[:content]&.strip
      else
        description = ''
      end
      description
    end

    #-------------------------------------------------------------
    # Extract image url from pages
    #-------------------------------------------------------------
    # Performs extract image url behavior.
    #
    # @return [Object] operation result.
    def extract_image_url
      @doc.at('meta[property="og:image"]')[:content] if @doc.at('meta[property="og:image"]')
    end
  end
end
