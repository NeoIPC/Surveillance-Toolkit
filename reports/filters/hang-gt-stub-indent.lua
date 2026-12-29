-- gt indents a stub row in the LaTeX output with `\hspace*{Npt}` at the
-- label's start — 3.75 pt per level of `tab_stub_indent()` — and the
-- reports' own deeper tree levels ride on en spaces (U+2002) before the
-- label text.  A styled stub cell stands in a group, `{\itshape
-- \hspace*{Npt} …}` for an italic rank row, so the indent may hide behind
-- the group's opening.  All of it stands on the first line alone: a label
-- long enough to wrap puts its continuation lines back at the cell margin,
-- and the row's level reads away on the wrap.  This filter gives each
-- indented stub cell a hanging indent instead: the first line keeps exactly
-- what gt gave it, and `\hangindent` holds every later line at the same
-- width.  gt's own space after the `\hspace*{Npt}` stands on the first line
-- too, so the hang counts it: `\fontdimen2\font` is read at the assignment,
-- where the cell's paragraph is built, before any style switch inside the
-- cell — a styled first line pays its own font's space while the hang
-- counts the base font's, and on Computer Modern the two differ by under
-- 0.2 pt.  The reading beats the filter's compile-time guess, which could
-- not know the cell's font at all.  The hang rides before the group,
-- where the cell's paragraph takes it as its own; it follows the direction
-- of a right-to-left paragraph rather than a hard-coded side, and
-- `hangafter=1` states the intent outright rather than trusting the
-- default.
--
-- Only the body of a longtable is the reports' gt output: an hspace behind
-- another column's `&`, an indented line in a note block, and gt's float
-- form (no longtable at all) all stand untouched, as does any line that
-- begins bare.  A stub cell whose style set an alignment stands in
-- `\multicolumn` instead, whose closing brace would not match a prepend at
-- the line's start; the reports set no alignment on a stub cell, and such a
-- line stays untouched.
if not FORMAT:match("latex") then
  return {}
end

-- U+2002 EN SPACE, the bytes the reports' `ia_indent_labels()` puts before
-- a label past `tab_stub_indent()`'s five levels, one per level.
local ENSPACE = "\226\128\130"

-- The group openings gt writes around a stub cell for its `cell_text`
-- weight and style, innermost last: a styled cell gets one group, and a
-- cell where style and weight both apply declares both in that one
-- group's opening. The consolidated opening stands first in the list,
-- since the step-in takes the openings in this order and its single-style
-- prefix would otherwise consume the group.
local SHAPE_OPENINGS = { "{\\itshape \\bfseries ", "{\\itshape ", "{\\bfseries " }

--- The label of a stub line with gt's style groups stepped into: an
--- unstyled line's own start, or what stands inside its openings.
--- @param line string
--- @return string
local function step_into_styles(line)
  local text = line
  local stepped = true
  while stepped do
    stepped = false
    for _, opening in ipairs(SHAPE_OPENINGS) do
      if text:sub(1, #opening) == opening then
        text = text:sub(#opening + 1)
        stepped = true
      end
    end
  end
  return text
end

--- The hanging width of `count` en spaces. An en space is half an em by
--- definition, so a level of them hangs that many half ems; the hang follows
--- that definition, a hair off wherever a font's en advance differs.
--- @param count number
--- @return string
local function em_of(count)
  local half = count * 0.5
  if half % 1 == 0 then
    return string.format("%d", half) .. "em"
  end
  return string.format("%.1f", half) .. "em"
end

--- The hang that holds the wrapped lines of one label, or nil where the
--- line's start carries no indent at all.
--- @param line string
--- @return string|nil
local function hang_of(line)
  local text = step_into_styles(line)
  -- Lua patterns escape with `%`, so the brace and star of gt's `\hspace*{Npt}`
  -- stand escaped here and a backslash in the pattern is one literal byte.
  local start, stop = text:find("^\\hspace%*%{[0-9%.]+pt%}")
  if start then
    local points = text:match("^\\hspace%*%{([0-9%.]+)pt%}")
    local pos = stop + 1
    -- The skip is lenient: gt's writer puts exactly one space after the
    -- brace, and its unstarred `cell_text` indent path puts none and never
    -- matches this pattern; the `\fontdimen2\font` in the returned hang
    -- counts that space as paid, which on gt's output it always is.
    if text:sub(pos, pos) == " " then
      pos = pos + 1
    end
    local spaces = 0
    while text:sub(pos, pos + #ENSPACE - 1) == ENSPACE do
      spaces = spaces + 1
      pos = pos + #ENSPACE
    end
    if spaces == 0 then
      if tonumber(points) == 0 then
        return nil
      end
      return "\\hangindent=\\dimexpr" .. points .. "pt+\\fontdimen2\\font"
        .. "\\relax \\hangafter=1 "
    end
    return "\\hangindent=\\dimexpr" .. points .. "pt+\\fontdimen2\\font+"
      .. em_of(spaces) .. "\\relax \\hangafter=1 "
  end
  if text:sub(1, #ENSPACE) == ENSPACE then
    local spaces = 0
    local pos = 1
    while text:sub(pos, pos + #ENSPACE - 1) == ENSPACE do
      spaces = spaces + 1
      pos = pos + #ENSPACE
    end
    return "\\hangindent=" .. em_of(spaces) .. " \\hangafter=1 "
  end
  return nil
end

--- @param blocks pandoc.Blocks
--- @return pandoc.Blocks|nil the rewritten blocks, or nil where none are
function Blocks(blocks)
  local changed = false
  local rewritten = {}
  for i = 1, #blocks do
    local block = blocks[i]
    local is_latex = block.t == "RawBlock"
      and (block.format == "latex" or block.format == "tex")
    if is_latex and block.text:find("\\begin{longtable", 1, true) then
      local lines = {}
      local in_longtable = false
      local in_nested_minipage = false
      local block_changed = false
      for line in (block.text .. "\n"):gmatch("([^\n]*)\n") do
        if line:find("\\begin{longtable", 1, true) then
          in_longtable = true
        elseif line:find("\\end{longtable", 1, true) then
          in_longtable = false
          in_nested_minipage = false
        elseif in_longtable then
          -- A minipage inside the table holds a note, not a stub cell.
          if in_nested_minipage then
            if line:find("\\end{minipage}", 1, true) then
              in_nested_minipage = false
            end
          elseif line:find("\\begin{minipage", 1, true) then
            in_nested_minipage = true
          else
            local hang = hang_of(line)
            if hang then
              line = hang .. line
              block_changed = true
            end
          end
        end
        lines[#lines + 1] = line
      end
      if block_changed then
        block = pandoc.RawBlock(block.format, table.concat(lines, "\n"))
        changed = true
      end
    end
    rewritten[i] = block
  end
  if not changed then
    return nil
  end
  return pandoc.Blocks(rewritten)
end
