# frozen_string_literal: true

# Idempotently adds baseline YARD comments to Ruby declarations.
# Run with: bundle exec ruby scripts/document_ruby_yard.rb

roots = %w[app lib config]
paths = roots.flat_map { |root| Dir.glob(File.join(root, '**/*.rb')) }
             .sort

paths.each do |path|
  lines = File.readlines(path, encoding: 'UTF-8')

  unless lines.any? { |line| line.match?(/^#\s*File:/) }
    insertion = 0
    insertion += 1 if lines.first&.match?(/^# frozen_string_literal:/)
    title = File.basename(path, '.rb').split('_').map(&:capitalize).join(' ')
    lines.insert(insertion, "# File: #{title}\n#\n# Defines the #{title.downcase} implementation.\n#\n")
  end

  lines.each_with_index do |line, index|
    next unless line.match?(/^\s*(?:class|module)\s+[^<\s]+/)

    indent = line[/^\s*/]
    declaration = line.strip
    name = declaration[/\A(?:class|module)\s+([^\s<]+)(?:\s*<.*)?/, 1]
    next unless name
    next if lines[index - 1]&.match?(/^\s*#/)

    block = [
      "#{indent}# #{name} provides application behavior for this part of Morfeo.\n",
      "#{indent}#\n"
    ]
    lines[index, 0] = block
  end

  lines =
    lines.each_with_index.with_object([]) do |(line, index), output|
      constant_match = line.match(/^\s*([A-Z][A-Z0-9_]*)\s*=/)
      if constant_match
        indent = line[/^\s*/]
        name = constant_match[1]
        if index.zero? || !lines[index - 1].match?(/^\s*#/)
          output << "#{indent}# #{name} stores configuration or implementation state.\n"
          output << "#{indent}#\n"
        end
        output << line
        next
      end

      match = line.match(/^\s*(?:def\s+(?:self\.)?([^\s(;]+)([^\n]*)|def\s+([^\n]+))/)
      unless match
        output << line
        next
      end

      already_documented = false
      j = index - 1
      while j >= 0 && (lines[j].match?(/^\s*#/) || lines[j].strip.empty?)
        already_documented ||= lines[j].include?('@return') || lines[j].include?('@param')
        j -= 1
      end
      if already_documented
        output << line
        next
      end

      indent = line[/^\s*/]
      signature = line.strip.sub(/\Adef\s+(?:self\.)?/, '')
      name = signature[/\A([^\s(;]+)[\s;(]?/, 1] || 'method'
      args_text = signature[/(?<=\().*(?=\))/m] || ''
      args =
        args_text.split(',').map(&:strip).reject(&:empty?).filter_map do |arg|
          arg = arg.sub(/\s*=.*/m, '').sub('&', '').sub('*', '').strip
          arg = arg.sub(/:\z/, '')
          arg unless arg.empty?
        end

      output << "#{indent}# Performs #{name.tr('_', ' ')} behavior.\n"
      output << "#{indent}#\n"
      args.each do |arg|
        output << "#{indent}# @param #{arg} [Object] argument supplied to the operation.\n"
      end
      output << "#{indent}# @return [Object] operation result.\n"
      output << line
    end

  File.write(path, lines.join, mode: 'w', encoding: 'UTF-8')
end

puts "Prepared YARD baseline in #{paths.length} Ruby files"
