# frozen_string_literal: true
# File: Extract Content
#
# Defines the extract content implementation.
#

# WebExtractorServices provides application behavior for this part of Morfeo.
#
module WebExtractorServices
  # ExtractContent provides application behavior for this part of Morfeo.
  #
  class ExtractContent < ApplicationService
    # Performs initialize behavior.
    #
    # @param doc [Object] argument supplied to the operation.
    # @param content_filter [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def initialize(doc, content_filter)
      @doc = doc
      @content_filter = content_filter
    end

    # Performs call behavior.
    #
    # @return [Object] operation result.
    def call
      if @doc.at(@content_filter).nil?
        handle_error('Contenido no encontrado')
      else
        @doc.css('script').remove
        @doc.css('style').remove
        @doc.css('a').remove
        sanitized_string = @doc.at(@content_filter).text.strip
        sanitized_string = sanitized_string.gsub(/[\n\r\t]/, '').squish
        result = { content: sanitized_string }
        handle_success(result)
      end
    end
  end
end
