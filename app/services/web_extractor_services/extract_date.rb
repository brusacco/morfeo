# frozen_string_literal: true
# File: Extract Date
#
# Defines the extract date implementation.
#

# WebExtractorServices provides application behavior for this part of Morfeo.
#
module WebExtractorServices
  # ExtractDate provides application behavior for this part of Morfeo.
  #
  class ExtractDate < ApplicationService
    # Performs initialize behavior.
    #
    # @param doc [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def initialize(doc)
      @doc = doc
      @parsed = false
      @date = nil
    end

    # Performs call behavior.
    #
    # @return [Object] operation result.
    def call
      if @doc.at('meta[property="article:published_time"]')
        @date = @doc.at('meta[property="article:published_time"]')[:content]
        @parsed = true
      elsif @doc.at('meta[property="article:modified_time"]') && @date.nil?
        @date = @doc.at('meta[property="article:modified_time"]')[:content]
        @parsed = true
      elsif @doc.at('script[type="application/ld+json"]') && @date.nil?
        @doc.search('script[type="application/ld+json"]').each do |script|
          ld_json_text = script.text
          @date = date_from_ld(ld_json_text)
          if @date
            @parsed = true
            break # Stop once a valid date is found
          end
        end
      elsif @doc.at_css('.entry-date') && @date.nil?
        @date = @doc.at_css('.entry-date')[:datetime]
        @parsed = true
      elsif @doc.at_css('time.date') && @date.nil?
        @date = @doc.at_css('time.date').text
        @parsed = false
      elsif @doc.at_css('.date') && @date.nil?
        @date = @doc.at_css('.date').text
        @parsed = false
      elsif @doc.at_css('time') && @date.nil?
        @date = @doc.at_css('time')[:datetime]
        @parsed = true
      elsif @doc.at_css('.dt') && @date.nil?
        @date = @doc.at_css('.dt').text
        @parsed = false
      elsif @doc.at_css('#container > section > div > div > div.col-sm-8 > div > div > div.title-post > ul > li:nth-child(1)') && @date.nil?
        @date = @doc.at_css('#container > section > div > div > div.col-sm-8 > div > div > div.title-post > ul > li:nth-child(1)').text
        @parsed = false
      elsif @doc.at('.publish-date') && @date.nil?
        @date = @doc.at('.publish-date').text
        @parsed = false
      elsif @doc.at('.Leer_cat') && @date.nil?
        @date = @doc.at('.Leer_cat').text.split('/').first
        @parsed = false
      elsif @doc.at('.NotasFecha') && @date.nil?
        @date = @doc.at('.NotasFecha').text
        @parsed = false
      elsif @doc.at('.post-date') && @date.nil?
        @date = @doc.at('.post-date').text
        @parsed = false
      elsif @doc.at('.LeerNoticiasTopFecha') && @date.nil?
        @date = @doc.at('.LeerNoticiasTopFecha').text
        @parsed = false
      elsif @doc.at('.mono-caps-condensed--md') && @date.nil?
        @date = @doc.at('.mono-caps-condensed--md').text
        @parsed = false
      elsif @doc.at('.fecha_detalle') && @date.nil?
        @date = @doc.at('.fecha_detalle').text
        @parsed = false
      elsif @doc.at('.title-post li:nth-child(1)') && @date.nil?
        @date = @doc.at('.title-post li:nth-child(1)').text
        @parsed = false
      elsif @doc.at('.Leer_img+ .Leer_redes') && @date.nil?
        @date = @doc.at('.Leer_img+ .Leer_redes').text
        @parsed = false
      elsif @doc.at('.news_category_and_date') && @date.nil?
        @date = @doc.at('.news_category_and_date').text
        @parsed = false
      elsif @doc.at('.conteindo__texto p:nth-child(1)') && @date.nil?
        @date = @doc.at('.conteindo__texto p:nth-child(1)').text
        @parsed = false
      elsif @doc.at('.main_content h4') && @date.nil?
        @date = @doc.at('.main_content h4').text
        @parsed = false
      elsif @doc.at_css('.modern-article-meta span:nth-child(2)') && @date.nil?
        @date = @doc.at_css('.modern-article-meta span:nth-child(2)').text
        @parsed = false
      elsif @doc.at('.c-hero__text--date') && @date.nil?
        @date = @doc.at('.c-hero__text--date').text
        @parsed = false
      elsif @doc.at_xpath('//figure[svg]/following-sibling::p[1]')&.text&.strip && @date.nil?
        @date = @doc.at_xpath('//figure[svg]/following-sibling::p[1]')&.text&.strip
        @parsed = false
      else
        @date = nil
      end

      if @date.nil?
        handle_error('Fecha no encontrada')
      else
        if @parsed
          # Date is already in a parseable format (ISO 8601, RFC 3339, etc.)
          begin
            @date = DateTime.parse(@date) if @date.is_a?(String)
          rescue ArgumentError => e
            Rails.logger.warn("[ExtractDate] Failed to parse date '#{@date}': #{e.message}")
            handle_error('Fecha no válida')
            return
          end
        else
          # Date needs translation and parsing
          @date = translate_crawled_date(@date)
          @date = strip_non_ascii(@date)
          @date = Chronic.parse(@date, endian_precedence: :little)
        end

        # Validate date range (must be within last 10 years and not more than 1 day in future)
        unless valid_date_range?(@date)
          Rails.logger.warn("[ExtractDate] Date out of range: #{@date}")
          return handle_error('Fecha fuera de rango')
        end

        # Convert to local timezone (America/Asuncion)
        @date = @date.in_time_zone('America/Asuncion')

        handle_success({ published_at: @date })
      end
    end

    #------------------------------------------------------------------------------------
    # Parse ld+json data
    #------------------------------------------------------------------------------------
    # Performs date from ld behavior.
    #
    # @param json_ld [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def date_from_ld(json_ld)
      return if json_ld.blank?

      data = JSON.parse(json_ld)
      date = find_key(data, 'datePublished')

      # Validate the date string
      return if date.blank?

      # Return the date if it's valid
      date
    rescue JSON::ParserError => e
      Rails.logger.warn("[ExtractDate] JSON-LD parsing error: #{e.message}")
      nil
    rescue StandardError => e
      Rails.logger.warn("[ExtractDate] Unexpected error parsing JSON-LD: #{e.message}")
      nil
    end

    #------------------------------------------------------------------------------------
    # Find a key in a JSON structure at any level (recursive)
    #------------------------------------------------------------------------------------
    # Performs find key behavior.
    #
    # @param data [Object] argument supplied to the operation.
    # @param key [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def find_key(data, key)
      return unless data

      case data
      when Array
        data.each do |item|
          result = find_key(item, key)
          return result if result.present?
        end
      when Hash
        return data[key] if data.key?(key) && data[key].present?

        data.each_value do |value|
          result = find_key(value, key)
          return result if result.present?
        end
      end
      nil
    rescue StandardError => e
      Rails.logger.warn("[ExtractDate] Error in find_key: #{e.message}")
      nil
    end

    #------------------------------------------------------------------------------------
    # TRANSLATE DATESs
    #------------------------------------------------------------------------------------
    # Performs translate crawled date behavior.
    #
    # @param date [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def translate_crawled_date(date)
      date.strip!
      date.gsub!('Fecha de publicacion:', '')
      date.gsub!('Publicado /', '')
      date.gsub!(/de enero|enero|ene/i, 'January')
      date.gsub!(/de febrero|febrero|feb/i, 'February')
      date.gsub!(/de marzo|marzo|mar/i, 'March')
      date.gsub!(/de abril|abril|abr/i, 'April')
      date.gsub!(/de mayo|mayo|may/i, 'May')
      date.gsub!(/de junio|junio|jun/i, 'Jun')
      date.gsub!(/de julio|julio|kul/i, 'July')
      date.gsub!(/de agosto|agosto|ago/i, 'August')
      date.gsub!(/de septiembre|septiembre|sep/i, 'September')
      date.gsub!(/de octubre|octubre|oct/i, 'October')
      date.gsub!(/de noviembre|noviembre|nov/i, 'November')
      date.gsub!(/de diciembre|diciembre|dic/i, 'December')
      date.gsub!(' de ', ' of ')
      date.gsub!(' del ', ' of ')
      date.gsub!(/ayer/i, 'yesterday')
      date.gsub!(/hoy/i, 'today')
      date.gsub!(/Hace/i, '')
      date.gsub!(/semanas/i, 'weeks ago')
      date.gsub!(/semana/i, 'week ago')
      date.gsub!(/horas/i, 'hours ago')
      date.gsub!(/días/i, 'days ago')
      date.gsub!(/día/i, 'day ago')
      date.gsub!(/\bmin\b/i, 'minutes ago')
      date.gsub!(' - ', ' ')
      date
    end

    private

    # Performs strip non ascii behavior.
    #
    # @param text [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def strip_non_ascii(text)
      text.gsub(/[^\x00-\x7F]/, '')
    end

    # Performs valid date range? behavior.
    #
    # @param date [Object] argument supplied to the operation.
    # @return [Object] operation result.
    def valid_date_range?(date)
      return false unless date

      # Must be within last 10 years
      return false if date < 10.years.ago

      # Not more than 1 day in future (allow for timezone differences)
      return false if date > 1.day.from_now

      true
    end
  end
end
