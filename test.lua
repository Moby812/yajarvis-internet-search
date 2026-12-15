-- Run from the project root. Simulate the subset of jarvis.* used by main.lua.
local calls, mode = {}, "web"
local result = [[<div data-type="web"><cite>https://example.org</cite>
<div class="title search-snippet-title">Метро</div>
<div class="content example">Открытие в <strong>1935</strong> году.</div></div>]]
jarvis = {
  settings = {direct=false, wiki=true},
  status = function() end,
  urlencode = function(s)
    return (s:gsub("[^%w%-_%.~]", function(c) return string.format("%%%02X", c:byte()) end))
  end,
  fetch = function(url, opts)
    calls[#calls+1] = url
    if mode == "offline" then error("timeout") end
    if url:find("https://ru.wikipedia.org/",1,true)==1 then
      return {ok=true, body=mode=="broken" and "invalid" or "fixture"}
    end
    return {ok=true, body=mode=="web" and result..result or "<html>CAPTCHA</html>"}
  end,
  json = {
    decode = function(body)
      assert(body=="fixture")
      return {pages={{title="Метро",excerpt="Подземная железная дорога."}}}
    end,
    encode = function(items)
      assert(#items==1, "expected duplicate removal")
      return items[1].source.." "..items[1].excerpt
    end
  }
}
local plugin = dofile("main.lua")
local cmd, tool = plugin.command, plugin.tools[1].handler
assert(cmd("включи свет")==nil and cmd("загуглите")==nil)
assert(cmd("поищи в интернете метро")==nil)
assert(cmd("загугли"):find("Что") and tool({query=string.rep("я",251)}):find("250"))
assert(#calls==0)
assert(cmd("загугли метро"):find("1935"))
assert(tool({query="метро & поезд"}):find("example.org Открытие в 1935",1,true))
assert(calls[2]:find("%26",1,true))
jarvis.settings.direct=true
assert(cmd("найди в интернете метро"):find("1935"))
mode="captcha"
assert(cmd("поищи в интернете метро"):find("Википедии"))
assert(tool({query="метро"}):find("Только Википедия"))
jarvis.settings.wiki=false
local before=#calls
assert(cmd("загугли метро"):find("Не удалось") and #calls==before+1)
jarvis.settings.wiki=true
for _,failure in ipairs({"broken","offline"}) do
  mode=failure
  assert(cmd("загугли метро"):find("Не удалось"))
end
print("OK")
