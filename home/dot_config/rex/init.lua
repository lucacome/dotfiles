-- Rex configuration migrated from tmux, Ghostty, and iTerm2.

-- cmd+k clears the terminal; the session picker moves to shift+cmd+k.
rex.bind("cmd+k", "com.superlogical.terminal.clear")

-- Send the tmux prefix through when pressed twice.
rex.bind("ctrl+a>ctrl+a", "pane.send_key", { key = "ctrl+a" })

-- Open OpenCode in a new tab, in the current pane's directory.
rex.action({
  name = "opencode_tab",
  title = "OpenCode: new tab",
  run = function(ctx)
    local proc = rex.block.call("com.superlogical.terminal", "process", {})
    local cwd = proc and (proc.foreground or proc.child or {}).cwd

    local created, err = rex.session.new_window({
      layout = rex.layout.block({
        flavor = "com.superlogical.terminal.shell",
        options = { command = { "opencode" }, cwd = cwd },
      }),
    })
    if err ~= nil then error(err, 0) end
    -- Focus goes to the new window server-side, but the app only shows it when
    -- it is told to select the window after learning about it.
    rex.exec({ "sleep", "0.1" })
    rex.client.queue("session.select", {
      session_id = ctx.session_id,
      window_id = created.window_id,
    })
    return created
  end,
})

rex.bind("ctrl+a>p", "opencode_tab")

-- tmux
rex.bind("ctrl+a>r", "client.tab.rename")
rex.bind("ctrl+a>ctrl+r", "client.config.reload")

rex.bind("ctrl+a>z", "pane.zoom")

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

