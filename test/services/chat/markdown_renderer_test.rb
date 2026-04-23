require "test_helper"

module Chat
  class MarkdownRendererTest < ActiveSupport::TestCase
    test "renders basic markdown" do
      html = MarkdownRenderer.call("Try **rice** with:\n\n- carrots\n- `eggs`")

      assert_includes html, "<strong>rice</strong>"
      assert_includes html, "<ul>"
      assert_includes html, "<li>carrots</li>"
      assert_includes html, "<code>eggs</code>"
    end

    test "normalizes compacted assistant bold sections" do
      html = MarkdownRenderer.call(
        "Based on the lookup results:***Banana:** Matched. It contains0.500g of fructan and2.600g of fructose.***Milk:** Information was not found."
      )

      assert_includes html, "<strong>Banana:</strong>"
      assert_includes html, "<strong>Milk:</strong>"
      assert_includes html, "contains 0.500g"
      assert_includes html, "and 2.600g"
      refute_includes html, ":***Banana"
      refute_includes html, "fructose.***Milk"
    end

    test "normalizes compacted sentence boundaries" do
      html = MarkdownRenderer.call("**Honey:** No information was found for honey.Therefore, status is unknown.")

      assert_includes html, "</p>\n<p>Therefore, status is unknown.</p>"
    end

    test "removes unsafe html and attributes" do
      html = MarkdownRenderer.call(%(<script>alert("x")</script>\n\n<a href="https://example.com" onclick="alert(1)">safe</a>))

      refute_includes html, "<script"
      refute_includes html, "onclick"
      assert_includes html, "safe"
    end

    test "preserves fenced code content safely" do
      html = MarkdownRenderer.call("```ruby\nputs '<tag>'\n```")

      assert_includes html, "<pre><code>"
      assert_includes html, "puts '&lt;tag&gt;'"
      refute_includes html, "<span"
      refute_includes html, "style="
    end

    test "handles unclosed fenced code block" do
      html = nil

      assert_nothing_raised do
        html = MarkdownRenderer.call("```ruby\nputs 1")
      end

      assert_includes html, "<pre><code>"
      assert_includes html, "puts 1"
    end

    test "adds safe attributes to links" do
      html = MarkdownRenderer.call("[FODMAP info](https://example.com/fodmap)")

      assert_includes html, %(href="https://example.com/fodmap")
      assert_includes html, %(target="_blank")
      assert_includes html, %(rel="nofollow noopener noreferrer")
    end

    test "does not keep dangerous link targets" do
      html = MarkdownRenderer.call("[bad](javascript:alert(1))")

      refute_includes html, "javascript:"
      refute_includes html, %(target="_blank")
    end
  end
end
