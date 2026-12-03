# frozen_string_literal: true

require 'fileutils'
require 'time'

module WoodsMapDevNotes
  # Formats and parses Markdown checkbox entries stored in tmp/ui-notes.md.
  module MarkdownCodec
    HEADING_RE = /\A- \[([ xX])\] \*\*#(\d+)\*\*\s+`([^`]+)`(?:\s+\(`([^`]+)`(?:,\s*`([^`]+)`)?\))?/

    module_function

    def format_entry(id, payload)
      lines = [heading_line(id, payload), "  - **Note:** #{sanitize(payload['note'])}"]
      append_detail(lines, 'Selector', payload['selector'], code: true)
      append_detail(lines, 'Partial', payload['partial'], code: true)
      append_detail(lines, 'Stimulus', payload['stimulus'], code: true)
      append_detail(lines, 'Region', payload['region'], code: true)
      append_detail(lines, 'Box / CSS', format_box_css(payload['rect'], payload['styles']), code: true)
      append_detail(lines, 'Context (untrusted page text)', payload['text'], quoted: true)
      "#{lines.join("\n")}\n"
    end

    def parse_entries(content)
      split_document(content).last.filter_map { |block| parse_block(block) }
    end

    def split_document(content)
      header_lines = []
      blocks = []
      current = nil
      content.each_line do |line|
        if line.match?(HEADING_RE)
          blocks << current.rstrip if current
          current = line.dup
        elsif current
          current << line
        else
          header_lines << line
        end
      end
      blocks << current.rstrip if current
      header = header_lines.join
      header = "# UI Review Notes\n\n" if header.strip.empty?
      ["#{header.rstrip}\n\n", blocks]
    end

    def block_id(block)
      match = HEADING_RE.match(block.lines.first.to_s)
      match ? match[2].to_i : nil
    end

    def sanitize(text)
      text.to_s.gsub(/\s+/, ' ').strip[0, 500]
    end

    def heading_line(id, payload)
      route = sanitize(payload['path'].to_s)
      route = '/' if route.empty?
      meta = [sanitize(payload['viewport'].to_s), sanitize(payload['theme'].to_s)]
             .reject(&:empty?).map { |v| "`#{v}`" }.join(', ')
      stamp = Time.now.getlocal.strftime('%Y-%m-%d %H:%M')
      meta.empty? ? "- [ ] **##{id}** `#{route}` · #{stamp}" : "- [ ] **##{id}** `#{route}` (#{meta}) · #{stamp}"
    end

    def append_detail(lines, label, value, code: false, quoted: false)
      clean = sanitize(value.to_s)
      return if clean.empty?

      formatted = if code then "`#{clean.gsub('`', "'")}`"
                  elsif quoted then %("#{clean.gsub('"', "'")}")
                  else clean
                  end
      lines << "  - **#{label}:** #{formatted}"
    end

    def format_box_css(rect, styles)
      parts = []
      if rect.is_a?(Hash) && rect['w']
        parts << "x=#{rect['x'].to_i} y=#{rect['y'].to_i} w=#{rect['w'].to_i} h=#{rect['h'].to_i}"
      end
      if styles.is_a?(Hash) && !styles.empty?
        css = styles.map { |k, v| "#{k}: #{v}" }.join('; ')
        parts << css unless css.empty?
      end
      parts.join(' · ')
    end

    def parse_block(block)
      lines = block.lines.map(&:rstrip)
      match = HEADING_RE.match(lines.first.to_s)
      return nil unless match

      {
        'id' => match[2].to_i, 'done' => match[1].downcase == 'x',
        'path' => match[3], 'viewport' => match[4].to_s, 'theme' => match[5].to_s,
        'note' => extract_field(lines, 'Note'),
        'selector' => extract_field(lines, 'Selector').delete('`'),
        'partial' => extract_field(lines, 'Partial').delete('`')
      }
    end

    def extract_field(lines, name)
      prefix = "  - **#{name}:** "
      line = lines.find { |l| l.start_with?(prefix) }
      line ? line.delete_prefix(prefix).strip : ''
    end
  end

  # Append-only Markdown checklist store for in-browser UI review notes.
  #
  # Lives under script/dev_notes/ (excluded from woods-map.gemspec) so it is
  # never shipped in a released gem.
  class Store
    DEFAULT_FILE = File.expand_path('../../tmp/ui-notes.md', __dir__)

    attr_reader :path

    def initialize(path: DEFAULT_FILE)
      @path = File.expand_path(path.to_s)
    end

    def list
      return [] unless File.exist?(@path)

      with_lock(File::LOCK_SH) { |io| MarkdownCodec.parse_entries(io.read) }
    end

    def append(payload)
      ensure_file!
      with_lock(File::LOCK_EX) do |io|
        content = io.read
        id = next_id(content)
        io.seek(0, IO::SEEK_END)
        io.write("#{separator(content)}#{MarkdownCodec.format_entry(id, payload)}")
        io.flush
        entry_summary(id, payload)
      end
    end

    def delete(id)
      target = id.to_i
      return false if target <= 0 || !File.exist?(@path)

      rewrite_blocks { |blocks| blocks.reject { |b| MarkdownCodec.block_id(b) == target } }
    end

    def clear(scope: 'done')
      return false unless File.exist?(@path)

      rewrite_blocks do |blocks|
        scope.to_s == 'all' ? [] : blocks.reject { |b| b.start_with?('- [x] ', '- [X] ') }
      end
    end

    private

    def ensure_file!
      FileUtils.mkdir_p(File.dirname(@path))
      File.write(@path, "# UI Review Notes\n\n") unless File.exist?(@path)
    end

    def with_lock(mode)
      open_mode = mode == File::LOCK_EX ? File::RDWR | File::CREAT : File::RDONLY
      File.open(@path, open_mode) do |io|
        io.flock(mode)
        yield io
      ensure
        io.flock(File::LOCK_UN)
      end
    end

    def next_id(content)
      ids = content.scan(/^- \[[ xX]\] \*\*#(\d+)\*\*/).flatten.map(&:to_i)
      (ids.max || 0) + 1
    end

    def separator(content)
      return '' if content.empty? || content.end_with?("\n\n")
      return "\n" if content.end_with?("\n")

      "\n\n"
    end

    def entry_summary(id, payload)
      {
        'id' => id, 'done' => false,
        'path' => MarkdownCodec.sanitize(payload['path'].to_s),
        'viewport' => MarkdownCodec.sanitize(payload['viewport'].to_s),
        'theme' => MarkdownCodec.sanitize(payload['theme'].to_s),
        'note' => MarkdownCodec.sanitize(payload['note'].to_s),
        'selector' => MarkdownCodec.sanitize(payload['selector'].to_s),
        'partial' => MarkdownCodec.sanitize(payload['partial'].to_s)
      }
    end

    def rewrite_blocks
      changed = false
      with_lock(File::LOCK_EX) do |io|
        header, blocks = MarkdownCodec.split_document(io.read)
        kept = yield blocks
        changed = kept.length != blocks.length
        next unless changed

        io.rewind
        io.truncate(0)
        body = kept.empty? ? '' : "#{kept.join("\n")}\n"
        io.write("#{header}#{body}")
        io.flush
      end
      changed
    end
  end
end
