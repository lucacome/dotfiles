-- Rex configuration migrated from tmux, Ghostty, and iTerm2.

-- cmd+k clears the terminal; the session picker moves to shift+cmd+k.
rex.bind("cmd+k", "com.superlogical.terminal.clear")

-- Send the tmux prefix through when pressed twice.
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })

-- Open a new tab in this session. The app only shows the window once it is
-- told to select it, so queue the select after the window exists.
local function new_tab(ctx, cwd, command)
  local created, err = rex.session.new_window({
    layout = rex.layout.block({
      flavor = "com.superlogical.terminal.shell",
      options = { cwd = cwd, command = command },
    }),
  })
  if err ~= nil then error(err, 0) end
  rex.exec({ "sleep", "0.1" })
  rex.client.queue("session.select", {
    session_id = ctx.session_id,
    window_id = created.window_id,
  })
  return created
end

-- Open OpenCode in a new tab, in the current pane's directory.
rex.action({
  name = "opencode_tab",
  title = "OpenCode: new tab",
  run = function(ctx)
    local proc = rex.block.call("com.superlogical.terminal", "process", {})
    local cwd = proc and (proc.foreground or proc.child or {}).cwd
    return new_tab(ctx, cwd, { "opencode" })
  end,
})

rex.bind("ctrl+a>shift+p", "opencode_tab")

-- tmux
rex.bind("ctrl+a>r", "client.tab.rename")
rex.bind("ctrl+a>ctrl+r", "client.config.reload")

rex.bind("ctrl+a>z", "pane.zoom")

rex.bind("ctrl+a>n", "client.tab.next")
rex.bind("ctrl+a>p", "client.tab.previous")
rex.bind("ctrl+a>t", "client.tab.move", { direction = "backward" })
rex.bind("ctrl+a>y", "client.tab.move", { direction = "forward" })

-- Quick terminal (tmux had no equivalent; Rex has no default key for it).
rex.bind("ctrl+a>q", "client.quick_terminal.toggle")

rex.bind("ctrl+a>shift+\\", "pane.split", { direction = "right" })
rex.bind("ctrl+a>\\", "pane.split", { direction = "down" })
rex.bind("ctrl+a>s", "pane.split", { direction = "right" })
rex.bind("ctrl+a>v", "pane.split", { direction = "down" })

-- Pane focus and pane movement are not bound here: option+h/j/k/l and
-- option+shift+h/j/k/l are AeroSpace bindings that hand off to Rex through
-- ~/.local/bin/rex-pane.sh, so one key moves panes in Rex and windows elsewhere.

-- tmux's prefix+l: go back to the last session, not just the last pane or tab.
-- Requires server 0.1.0-preview.22 or later (focus history API).
rex.action({
  name = "last_session",
  title = "Last Session",
  category = "Session",
  keywords = "last previous back tmux",
  run = function(ctx)
    local r = rex.call("focus_history.reverse", { not_session_id = ctx.session_id })
    if r and r.reversed then
      rex.client.queue("session.select", {
        session_id = r.session_id,
        window_id = r.window_id,
      })
    end
  end,
})
rex.bind("ctrl+a>l", "last_session")


-- tmux's repeatable bindings, `bind -r`: the resize key does the first step
-- and enters the repeat mode, so , or . keeps resizing until escape.
-- Exclusive, so a mistyped letter doesn't leak into the terminal.
rex.mode("repeat", { exclusive = true })
rex.action({
  name = "resize_begin",
  title = "Resize Pane and Repeat",
  category = "Pane",
  keywords = "resize repeat tmux",
  run = function(ctx, args)
    rex.client.queue("pane.resize", args)
    rex.client.queue("client.mode.enter", { name = "repeat" })
  end,
})

rex.bind("ctrl+a>,", "resize_begin", { amount = 20, direction = "left" })
rex.bind("repeat/,", "pane.resize", { amount = 20, direction = "left" })
rex.bind("ctrl+a>.", "resize_begin", { amount = 20, direction = "right" })
rex.bind("repeat/.", "pane.resize", { amount = 20, direction = "right" })
rex.bind("ctrl+a>-", "resize_begin", { amount = 7, direction = "down" })
rex.bind("repeat/-", "pane.resize", { amount = 7, direction = "down" })
rex.bind("ctrl+a>=", "resize_begin", { amount = 7, direction = "up" })
rex.bind("repeat/=", "pane.resize", { amount = 7, direction = "up" })
rex.bind("repeat/b", "pane.balance")

rex.bind("ctrl+a>c", "client.tab.new")
rex.bind("ctrl+a>shift+x", "pane.close")
rex.bind("ctrl+a>b", "pane.balance")
rex.bind("ctrl+a>o", "session.switch")

-- tmux's prefix+^C: new window in the home directory.
rex.action({
  name = "home_tab",
  title = "New Tab in Home",
  category = "Session",
  keywords = "home new tab",
  run = function(ctx)
    return new_tab(ctx, os.getenv("HOME"))
  end,
})
rex.bind("ctrl+a>ctrl+c", "home_tab")

-- tmux-sessionx with zoxide: pick a directory and open it in a new tab.
rex.action({
  name = "zoxide_tab",
  title = "New Tab in Project…",
  category = "Session",
  keywords = "zoxide jump project sessionx fzf",
  run = function(ctx)
    local r, err = rex.exec({ "/opt/homebrew/bin/zoxide", "query", "-l" })
    if r == nil then error(err, 0) end
    if not r.ok then error(r.stderr, 0) end

    local items = {}
    for line in r.stdout:gmatch("[^\n]+") do
      items[#items + 1] = {
        id = line,
        title = line:match("[^/]+$") or line,
        subtitle = line,
        icon = "folder",
      }
      if #items == 2000 then break end
    end

    local dir = rex.ui.pick({
      title = "Open project in a new tab",
      placeholder = "Filter projects",
      items = items,
    })
    if dir == nil then return end
    return new_tab(ctx, dir)
  end,
})
rex.bind("ctrl+a>g", "zoxide_tab")

-- Used by ~/.local/bin/rex-pane.sh: whether the focused pane has a neighbour
-- in a direction. Without one, the key goes to AeroSpace so focus or the
-- whole window moves instead of being eaten by a no-op pane action.
rex.action({
  name = "pane_neighbor",
  title = "Pane Neighbor",
  category = "Developer",
  args = { direction = "string" },
  run = function(ctx, args)
    local view, err = rex.session.view({})
    if err ~= nil then error(err, 0) end

    local rects, focused, focused_id = {}, nil, nil
    for _, w in ipairs(view.windows or {}) do
      if w.window_id == view.active_window_id then
        focused_id = w.focused_block_id
        local function walk(node)
          if node.block_id then
            if node.block_id == focused_id then focused = node.rect end
            rects[#rects + 1] = { id = node.block_id, rect = node.rect }
          elseif node.split then
            walk(node.split.before)
            walk(node.split.after)
          end
        end
        for _, layer in ipairs(w.layers or {}) do
          if layer.kind == "tiled" and layer.layout then walk(layer.layout) end
        end
      end
    end

    if focused == nil then error("no focused pane", 0) end

    local fx, fy, fw, fh = focused[1], focused[2], focused[3], focused[4]
    -- Rects are normalized window fractions (0..1); layout math is exact
    -- in f64, so a tight epsilon suffices and 0.5 would falsely match.
    local eps, found = 1e-6, false
    for _, b in ipairs(rects) do
      local x, y, w2, h2 = b.rect[1], b.rect[2], b.rect[3], b.rect[4]
      local touches = {
        left = math.abs(x + w2 - fx) < eps and math.max(y, fy) < math.min(y + h2, fy + fh),
        right = math.abs(x - (fx + fw)) < eps and math.max(y, fy) < math.min(y + h2, fy + fh),
        up = math.abs(y + h2 - fy) < eps and math.max(x, fx) < math.min(x + w2, fx + fw),
        down = math.abs(y - (fy + fh)) < eps and math.max(x, fx) < math.min(x + w2, fx + fw),
      }
      if b.id ~= focused_id and touches[args.direction] then found = true end
    end
    return { neighbor = found }
  end,
})

-- Jump to panes whose program is waiting on you (blocked), then ones that just
-- finished (done). Programs report this with OSC 7501; opencode does.
local waiting_rank = { blocked = 1, done = 2 }

local function waiting_panes()
  local panes = {}
  -- A connection can only read the blocks of the session it is attached to.
  -- Attach to all of them for this call, or every session but the current fails.
  local sessions, attach_err = rex.call("session.attach_all", { event_scope = "all" })
  if attach_err ~= nil then error(attach_err, 0) end
  for _, session in ipairs((sessions or {}).sessions or {}) do
    local blocks = (rex.call("session.list_blocks", { session_id = session.session_id }) or {}).blocks or {}
    for _, block in ipairs(blocks) do
      if block.placement == "placed" and block.creator_name == "com.superlogical.terminal" then
        local status = rex.call("block.method", {
          session_id = session.session_id,
          block_id = block.block_id,
          method = "program_status",
        })
        local best
        for _, record in ipairs((status or {}).records or {}) do
          local rank = waiting_rank[record.state]
          if rank and (not best or rank < best.rank) then
            best = { rank = rank, updated_at = record.updated_at }
          end
        end
        if best then
          panes[#panes + 1] = {
            session_id = session.session_id,
            window_id = block.window_id,
            block_id = block.block_id,
            rank = best.rank,
            updated_at = best.updated_at,
          }
        end
      end
    end
  end
  table.sort(panes, function(a, b)
    if a.rank ~= b.rank then return a.rank < b.rank end
    if a.updated_at ~= b.updated_at then return a.updated_at > b.updated_at end
    return a.block_id < b.block_id
  end)
  return panes
end

rex.action({
  name = "focus_waiting",
  title = "Focus Pane Waiting for Input",
  category = "Pane",
  keywords = "agent blocked permission done waiting",
  args = { direction = "string" },
  run = function(ctx, args)
    local panes = waiting_panes()
    if #panes == 0 then return { focused = false } end
    -- Stay put if the current pane is already the only one waiting.
    local target = panes[1]
    for i, pane in ipairs(panes) do
      if pane.block_id == ctx.block_id then
        local step = args.direction == "next" and 1 or -1
        target = panes[(i - 1 + step) % #panes + 1]
        break
      end
    end
    if target.session_id ~= ctx.session_id then
      rex.client.queue("session.select", {
        session_id = target.session_id,
        window_id = target.window_id,
      })
    end
    rex.call("session.focus_block", {
      session_id = target.session_id,
      block_id = target.block_id,
    })
    return { focused = true, block_id = target.block_id }
  end,
})

-- `'` is tmux's other-pane key and is free behind your prefix.
rex.bind("ctrl+a>'", "focus_waiting", { direction = "next" })
rex.bind("ctrl+a>shift+'", "focus_waiting", { direction = "previous" })

