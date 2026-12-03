# frozen_string_literal: true
# File: Entry Processor
#
# Defines the entry processor implementation.
#

# ProxyCrawlerServices provides application behavior for this part of Morfeo.
#
module ProxyCrawlerServices
  # Processes individual article entries: extraction, creation, and enrichment
  # Uses proxy-fetched content instead of Selenium driver
  class EntryProcessor < ApplicationService
    # Performs initialize behavior.
    #
    # @param proxy_client [Object] argument supplied to the operation.
    # @param site [Object] argument supplied to the operation.
    # @param url [Object] argument supplied to the operation.
    # @param skip_exist_check: false [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def initialize(proxy_client:, site:, url:, skip_exist_check: false)
      @proxy_client = proxy_client
      @site = site
      @url = url
      @skip_exist_check = skip_exist_check
    end

    # Performs call behavior.
    #
    # @return [Object] operation result.
    def call
      # Check if entry already exists (unless already checked in batch)
      unless @skip_exist_check
        existing_entry = Entry.find_by(url: @url)
        if existing_entry
          Rails.logger.info("Entry already exists: #{existing_entry.title}")
          return handle_success(entry: existing_entry, created: false)
        end
      end

      # Fetch article page via proxy
      # Use site's content_filter as waitSelector if available
      # This ensures scrape.do waits for the main content element to appear (up to 10 seconds)
      wait_selector = @site.content_filter.present? ? @site.content_filter : nil
      
      if wait_selector.present?
        Rails.logger.info("Using waitSelector for article: #{wait_selector}")
      end
      
      response = @proxy_client.fetch(@url, wait_selector: wait_selector)
      
      unless response.success?
        Rails.logger.error("Failed to fetch #{@url}: #{response.error}")
        return handle_error("Failed to fetch URL")
      end

      # Parse page content
      doc = Nokogiri::HTML(response.body)

      # Create and enrich entry
      entry = create_entry(doc)
      enrich_entry(entry, doc)

      Rails.logger.info("Successfully processed: #{entry.title}")
      handle_success(entry: entry, created: true)
    rescue StandardError => e
      Rails.logger.error("EntryProcessor error for #{@url}: #{e.message}")
      Rails.logger.error(e.backtrace.first(5).join("\n"))
      handle_error(e.message)
    end

    private

    # Performs create entry behavior.
    #
    # @param doc [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def create_entry(doc)
      Entry.create_with(site: @site).find_or_create_by!(url: @url) do |entry|
        # Extract basic information
        extract_basic_info(entry, doc)
        
        # Extract content if filter available
        extract_content(entry, doc) if @site.content_filter.present?
        
        # Extract and validate publication date
        extract_date(entry, doc)
      end
    end

    # Performs enrich entry behavior.
    #
    # @param entry [Object] argument supplied to the operation.
    # @param doc [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def enrich_entry(entry, doc)
      # Batch all enrichment data
      enrichment_data = {}

      # Extract tags
      tags = extract_tags(entry)
      
      # Note: Facebook stats commented out in original, keeping same
      # stats = extract_facebook_stats(entry)
      # enrichment_data.merge!(stats) if stats.present?

      # Single database update with all enrichment data
      if enrichment_data.present?
        entry.update!(enrichment_data)
      end

      # Update tags separately (uses acts_as_taggable_on)
      if tags.present?
        entry.tag_list.add(tags)
        entry.save!
      end

      # Set sentiment polarity if entry belongs to any monitored topic
      entry.set_polarity if entry.belongs_to_any_topic?

      entry
    end

    # =========================================================================
    # Extraction Methods
    # =========================================================================

    # Performs extract basic info behavior.
    #
    # @param entry [Object] argument supplied to the operation.
    # @param doc [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def extract_basic_info(entry, doc)
      result = WebExtractorServices::ExtractBasicInfo.call(doc)
      
      if result.success?
        entry.assign_attributes(result.data)
      else
        Rails.logger.warn("Basic info extraction failed: #{result.error}")
      end
    end

    # Performs extract content behavior.
    #
    # @param entry [Object] argument supplied to the operation.
    # @param doc [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def extract_content(entry, doc)
      result = WebExtractorServices::ExtractContent.call(doc, @site.content_filter)
      
      if result.success?
        entry.assign_attributes(result.data)
      else
        Rails.logger.warn("Content extraction failed: #{result.error}")
      end
    end

    # Performs extract date behavior.
    #
    # @param entry [Object] argument supplied to the operation.
    # @param doc [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def extract_date(entry, doc)
      result = WebExtractorServices::ExtractDate.call(doc)
      
      if result.success?
        entry.assign_attributes(result.data)
        Rails.logger.debug("Date extracted: #{result.data}")
      else
        Rails.logger.error("Date extraction failed: #{result.error}")
        # Date is critical - raise exception if missing
        raise "Date extraction failed for #{@url}"
      end
    end

    # Performs extract tags behavior.
    #
    # @param entry [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def extract_tags(entry)
      result = WebExtractorServices::ExtractTags.call(entry.id)
      
      if result.success?
        result.data
      else
        Rails.logger.warn("Tag extraction failed: #{result.error}")
        []
      end
    end

    # Keeping for future use (commented out in original)
    # Performs extract facebook stats behavior.
    #
    # @param entry [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def extract_facebook_stats(entry)
      result = FacebookServices::UpdateStats.call(entry.id)
      
      if result.success?
        result.data
      else
        Rails.logger.debug("Facebook stats extraction failed: #{result.error}")
        nil
      end
    end
  end
end

