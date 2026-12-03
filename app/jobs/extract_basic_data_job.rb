# frozen_string_literal: true
# File: Extract Basic Data Job
#
# Defines the extract basic data job implementation.
#

# ExtractBasicDataJob provides application behavior for this part of Morfeo.
#
class ExtractBasicDataJob < ApplicationJob
  queue_as :default

  # Performs perform behavior.
  #
  # @param entry_id [Object] argument supplied to the operation.
  # @param page [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def perform(entry_id, page)
    WebExtractorServices::ExtractBasicInfo.call(entry_id, page)
  end
end
