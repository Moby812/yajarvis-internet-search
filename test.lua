-- Offline fixtures. No network or personal credentials needed.
local calls,logs,mode={},{},"default"
local settings={wiki=true,news=true,ddg=false}
local now,storage=1797087600000,{}
local html=[[<a class="result__a">Title</a><a class="result__url">example.org</a><a class="result__snippet">Found</a>]]
local feed=[[<rss><item><title>A &amp; B - Example</title><pubDate>Sat, 12 Dec 2026 13:32:13 GMT</pubDate><source>Example</source></item></rss>]]
jarvis={
  settings=settings, now=function() return now end,
  store={get=function(k) return storage[k] end,set=function(k,v) storage[k]=v end},
  status=function() end, norm=function(s) return s end,
  log=function(msg) logs[#logs+1]=msg end,
  urlencode=function(s) return (s:gsub("[^%w%-_%.~]",function(c) return string.format("%%%02X",c:byte()) end)) end,
  fetch=function(url,opts)
    calls[#calls+1]=url
    if mode=="offline" then error("timeout") end
    if url:find("news.google.com",1,true) then
      assert(url:find("/rss/search?",1,true) and url:find("&q=",1,true))
      return {ok=true,body=feed}
    end
    if url:find("duckduckgo",1,true) then
      if mode=="success" then return {ok=true,status=200,body=html} end
      if type(mode)=="number" then return {ok=false,status=mode,body=""} end
      return {ok=true,status=200,body="anomaly-modal"}
    end
    assert(opts.headers["User-Agent"] and url:find(".wikipedia.org/",1,true))
    return {ok=true,body="wiki"}
  end,
  json={
    decode=function(body)
      if body=="wiki" then return {pages={{title="Метро",excerpt="В <b>1935</b> году."}}} end
      error("invalid")
    end,
    encode=function(items)
      local t={}
      for _,v in ipairs(items) do t[#t+1]=v.source.." "..(v.excerpt or v.headline) end
      return table.concat(t," ")
    end
  }
}
local plugin=dofile("main.lua")
assert(not plugin.command and #plugin.tools==1)
local run=plugin.tools[1].handler
assert(run(nil):find("Уточни") and run({query="новости"}):find("Уточни") and #calls==0)
local out=run({query="метро"})
assert(out:find("1935") and out:find("A & B") and #calls==2)
out=run({query="тема",kind="news",period="day"})
assert(#calls==3 and calls[3]:find("when%3A1d",1,true) and not out:find("1935"))
settings.ddg=true
assert(run({query="метро"}):find("1935"))
assert(calls[4]:find("html.duckduckgo.com",1,true))
local before=#calls
assert(run({query="метро"}):find("1935") and #calls==before+2)
mode="offline"
assert(run({query="метро"}):find("не удалось"))
settings.ddg,settings.wiki,settings.news=false,false,false
before=#calls
assert(run({query="метро"}):find("не удалось") and #calls==before)
assert(not table.concat(logs):find("метро"))
settings.ddg,settings.wiki,mode=nil,true,202
for i,minutes in ipairs({5,30,60,1440,1440}) do
  run=dofile("main.lua").tools[1].handler
  now=now+minutes*60000-1
  before=#calls
  assert(run({query="test"}):find("1935") and #calls==before+1)
  now=now+1
  if i==3 then mode=429 elseif i==5 then mode="success" end
  out=run({query="test"})
  assert(calls[before+2]:find("duckduckgo",1,true))
end
assert(out:find("Found") and storage.ddg_pause==nil)
before=#calls
assert(run({query="test"}):find("Found") and #calls==before)
now=now+4999
assert(run({query="other"}):find("1935") and #calls==before+1)
now=now+1
mode=429
assert(run({query="other"}):find("1935") and storage.ddg_pause.level==1)
before=#calls
assert(run({query="test"}):find("Found") and #calls==before)
now=now+895000
mode="success"
assert(run({query="test"}):find("Found") and #calls==before+1)
print("OK")
