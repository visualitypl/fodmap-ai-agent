require "commonmarker"

module Chat
  class MarkdownRenderer < Service
    ALLOWED_TAGS = %w[
      a blockquote br code em li ol p pre strong ul
    ].freeze
    ALLOWED_ATTRIBUTES = %w[
      href rel target title
    ].freeze
    LINK_REL = "nofollow noopener noreferrer"
    MARKDOWN_OPTIONS = {
      render: {
        hardbreaks: true,
        unsafe: false,
        github_pre_lang: false
      }
    }.freeze
    MARKDOWN_PLUGINS = {
      syntax_highlighter: nil
    }.freeze

    def initialize(markdown = nil)
      @markdown = markdown
    end

    def call
      html = Commonmarker.to_html(
        normalized_markdown(@markdown.to_s),
        options: MARKDOWN_OPTIONS,
        plugins: MARKDOWN_PLUGINS
      )

      sanitized_html = sanitizer.sanitize(
        html,
        tags: ALLOWED_TAGS,
        attributes: ALLOWED_ATTRIBUTES
      )

      with_safe_link_attributes(sanitized_html).html_safe
    rescue StandardError => e
      Rails.logger.warn("[Chat::MarkdownRenderer] #{e.class}: #{e.message}")
      ERB::Util.html_escape(@markdown.to_s).to_s.html_safe
    end

    private

    def normalized_markdown(markdown)
      markdown = normalize_compacted_assistant_markdown(markdown)
      return markdown unless unmatched_fenced_code_block?(markdown)

      "#{markdown}\n```"
    end

    def normalize_compacted_assistant_markdown(markdown)
      outside_fenced_code(markdown) do |text|
        text
          .gsub(/([^\s])\*\*\*([^*\n]{1,80}?:)\*\*/, "\\1\n\n**\\2**")
          .gsub(/([.!?])([A-Z][[:alpha:]])/, "\\1\n\n\\2")
          .gsub(/([[:alpha:]])(\d)/, "\\1 \\2")
      end
    end

    def outside_fenced_code(markdown)
      markdown.split(/^(\s*```.*$)/).each_with_object([ +"", false ]) do |part, state|
        output, in_fence = state
        if part.match?(/^\s*```/)
          output << part
          state[1] = !in_fence
        elsif in_fence
          output << part
        else
          output << yield(part)
        end
      end.first
    end

    def unmatched_fenced_code_block?(markdown)
      markdown.scan(/^\s*```/).length.odd?
    end

    def sanitizer
      @sanitizer ||= Rails::HTML5::SafeListSanitizer.new
    end

    def with_safe_link_attributes(html)
      fragment = Nokogiri::HTML5.fragment(html)
      fragment.css("a[href]").each do |link|
        next if link["href"].blank?

        link["target"] = "_blank"
        link["rel"] = LINK_REL
      end
      fragment.to_html
    end
  end
end
