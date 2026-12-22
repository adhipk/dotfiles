-- GFM's reader retains raw HTML even with -raw_html in Pandoc 3.8.3.
-- Render it as literal text, preserving the clipboard service's existing policy.
function RawInline(element)
  return pandoc.Str(element.text)
end

function RawBlock(element)
  return pandoc.Para({pandoc.Str(element.text)})
end
