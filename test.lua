-- Offline fixtures. No network or personal credentials needed.
local calls,logs,mode={},{},"default"
local settings={wiki=true,news=true,ddg=false,freeserp=false,mwmbl=false}
local now,storage=1797087600000,{}
-- Routing fixtures echo the requested topic. Relevance tests below use fixed results.
local fixtureTitle
local function requestTitle(url)
  return (url:match("[?&]q=([^&]*)"):gsub("%%(%x%x)",function(hex) return string.char(tonumber(hex,16)) end))
end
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
      if mode=="success" then return {ok=true,status=200,body=html:gsub("Title",function() return requestTitle(url) end)} end
      if type(mode)=="number" then return {ok=false,status=mode,body=""} end
      return {ok=true,status=200,body="anomaly-modal"}
    end
    assert(opts.headers["User-Agent"] and url:find(".wikipedia.org/",1,true))
    fixtureTitle=requestTitle(url)
    return {ok=true,body="wiki"}
  end,
  json={
    decode=function(body)
      if body=="wiki" then return {pages={{title=fixtureTitle,excerpt="В <b>1935</b> году."}}} end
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
assert(out:find("1935") and not out:find("A & B") and #calls==2)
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
local fetch,decode=jarvis.fetch,jarvis.json.decode
local responses={["freeserp.ai"]="free",["api.mwmbl.org"]="mwmbl"}
jarvis.fetch=function(url,opts)
  local body=responses[url:match("^https://([^/]+)")]
  if not body then return fetch(url,opts) end
  calls[#calls+1]=url
  if body==429 then return {status=429,ok=false} end
  fixtureTitle=requestTitle(url)
  return {status=200,ok=true,body=body}
end
jarvis.json.decode=function(body)
  if body=="empty" then return {results={}} end
  if body=="free" or body=="mwmbl" then
    local row={url="https://example.org/path",title=fixtureTitle}
    row[body=="free" and "snippet" or "content"]="<b>"..body.."</b>"
    return {results={false,{},row,row}}
  end
  return decode(body)
end
settings.freeserp,settings.mwmbl,settings.news=nil,nil,true
calls={}
out=run({query="A & B"})
assert(out:find("example.org free") and #calls==1 and calls[1]:find("freeserp.ai/api.php?index=web&size=4&q=A%20%26%20B",1,true))
assert(run({query="A & B"})==out and #calls==1)
settings.freeserp=false
assert(run({query="A & B"}):find("example.org mwmbl") and #calls==2)
assert(calls[2]:find("api.mwmbl.org/api/v2/search/?q=",1,true))
settings.freeserp=true
now=now+5000
responses["freeserp.ai"],responses["api.mwmbl.org"]=429,"empty"
assert(run({query="fallback"}):find("Found") and #calls==5)
now=now+999
assert(run({query="limited"}):find("1935") and #calls==7)
now=now+1
responses["api.mwmbl.org"]="mwmbl"
assert(run({query="retry"}):find("example.org mwmbl") and #calls==8)
now=now+300000
responses["freeserp.ai"]="invalid"
assert(run({query="invalid"}):find("example.org mwmbl") and #calls==10)
assert(run({query="A & B",kind="news"}):find("A & B") and #calls==11)
settings.priority="Википедия"
calls={}
assert(run({query="A & B"}):find("1935") and #calls==1 and calls[1]:find("wikipedia",1,true))
assert(run({query="A & B",kind="news"}):find("A & B") and #calls==2)
settings.priority="Google Новости"
assert(run({query="A & B"}):find("A & B") and #calls==3)
now=now+5000
responses["freeserp.ai"]="free"
settings.priority="Mwmbl"
assert(run({query="A & B"}):find("example.org mwmbl") and #calls==4)
settings.priority="DuckDuckGo"
assert(run({query="A & B"}):find("Found") and #calls==5)
settings.priority="Википедия"
settings.wiki=false
assert(run({query="disabled"}):find("example.org free") and #calls==6)
settings.wiki=true
now=now+5000
local originalDecode=jarvis.json.decode
jarvis.json.decode=function(body)
  if body=="wiki" then return {pages={}} end
  return decode(body)
end
settings.freeserp,settings.mwmbl,settings.ddg=false,false,false
assert(run({query="A & B"}):find("A & B") and #calls==8)
-- Explicit web takes precedence over a stray publication period.
settings.priority,settings.freeserp="FreeSerp",true
jarvis.json.decode=originalDecode
calls={}
now=now+5000
local release={kind="web",period="month",query="Paramount Sonic the Hedgehog animated event film December 22 2028 Sonic 4 March 19 2027 Variety Deadline Europe"}
assert(run(release):find("example.org free") and #calls==1 and calls[1]:find("freeserp.ai",1,true))
settings.priority="Википедия"
assert(run(release):find("1935") and #calls==2)
release.kind="news"
run(release)
assert(#calls==3 and calls[3]:find("when%3A30d",1,true))
release.kind=nil
run(release)
assert(#calls==4 and calls[4]:find("when%3A30d",1,true))
settings.priority="FreeSerp"
settings.mwmbl=true
calls={}
now=now+5000
jarvis.json.decode=function(body)
  if body=="free" then return {results={
    {url="https://example.org",title="Path of Exile 3.2.0 Patch Notes",snippet="Bestiary League"},
    {url="https://example.org",title="Path of Exile 2",snippet="Common errors"}
  }} end
  if body=="mwmbl" then return {results={
    {url="https://example.org",title="Path of Exile 2 — патч",content="Test version"}
  }} end
  return originalDecode(body)
end
local patch={kind="web",period="month",query="Path of Exile 2 последний патч 15 декабря 2026 официальные патчноуты"}
out=run(patch)
assert(#calls==2 and out:find("Test version") and not out:find("Bestiary"))
assert(run(patch)==out and #calls==2)
local template=feed
local function article(title) return (template:gsub("A &amp; B",title)) end
feed=article("Warhammer update")..article("Path of Exile 2")..article("Path of Exile 2 новый патч update")
out=run({kind="news",period="month",query="Path of Exile 2 latest patch December 2026 update"})
assert(out:find("новый патч") and not out:find("Warhammer") and calls[3]:find("Path%20of%20Exile%202%20latest",1,true))
-- Rank unrelated topics with the same rules as every other search.
feed=article("новый музей музей музей")..article("музей история")..article("музей история космос")
out=run({kind="news",query="музей история космос"})
assert(not out:find("новый музей") and out:find("космос") and out:find("Example музей история космос Example музей история",1,true))
feed=article("Sonic 3 release date 2 May")..article("Sonic 4 release date")
out=run({kind="news",query="Sonic 4 release date"})
assert(out:find("Sonic 4") and not out:find("Sonic 3"))
feed=article("метрополитен")..article("машина")
assert(run({kind="news",query="метро"}):find("не удалось"))
print("OK")
