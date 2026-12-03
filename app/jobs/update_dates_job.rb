# frozen_string_literal: true
# File: Update Dates Job
#
# Defines the update dates job implementation.
#

# UpdateDatesJob provides application behavior for this part of Morfeo.
#
class UpdateDatesJob < ApplicationJob
  queue_as :default

  # Performs perform behavior.
  #
  # @param entry_id [Object] argument supplied to the operation.
  # @return [Object] operation result.
  def perform(entry_id)
    entry = Entry.find(entry_id)
    doc = Nokogiri::HTML(URI.parse(entry.url).open)
    result = WebExtractorServices::ExtractDate.call(doc)
    entry.update!(result.data) if result.success?
    Rails.logger.debug { "Update-date #{entry.url} - #{result.data}" }
  end
end
