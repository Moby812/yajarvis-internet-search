-- Offline fixtures. No network or personal credentials needed.
local calls,logs,mode={},{},"default"
local settings={mode="Быстрый",specialized=false,read_pages=false,wiki=true,news=true,ddg=false,freeserp=false,mwmbl=false}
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
  status=function() end,
  norm=function(s)
    local result={}
    for _,code in utf8.codes(s) do
      if code>=0x410 and code<=0x42f then code=code+32 end
      if code==0x401 or code==0x451 then code=0x435 end
      local c=utf8.char(code)
      result[#result+1]=(c:match("%w") or code>=0x430 and code<=0x44f) and c:lower() or " "
    end
    return (table.concat(result):gsub("%s+"," "):gsub("^%s*(.-)%s*$","%1"))
  end,
  log=function(msg) logs[#logs+1]=msg end,
  urlencode=function(s) return (s:gsub("[^A-Za-z0-9%-_%.~]",function(c) return string.format("%%%02X",c:byte()) end)) end,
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
assert(out:find("example.org free") and #calls==1 and calls[1]:find("freeserp.ai/api.php?index=web&size=10&q=A%20%26%20B",1,true))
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
settings.wiki=false
local patch={kind="web",period="month",query="Path of Exile 2 последний патч 15 декабря 2026 официальные патчноуты"}
out=run(patch)
assert(#calls==3 and out:find("Слабое совпадение") and out:find("Test version") and not out:find("Bestiary"))
now=now+5000
assert(run(patch)==out and #calls==6)
local template=feed
local function article(title) return (template:gsub("A &amp; B",title)) end
feed=article("Warhammer update")..article("Path of Exile 2")..article("Path of Exile 2 новый патч update")
out=run({kind="news",period="month",query="Path of Exile 2 latest patch December 2026 update"})
assert(out:find("новый патч") and not out:find("Warhammer") and calls[#calls]:find("Path%20of%20Exile%202%20latest",1,true))
-- Rank unrelated topics with the same rules as every other search.
feed=article("новый музей музей музей")..article("музей история")..article("музей история космос")
out=run({kind="news",query="музей история космос"})
assert(not out:find("новый музей") and out:find("космос") and out:find("Example музей история космос Example музей история",1,true))
feed=article("Sonic 3 release date 2 May")..article("Sonic 4 release date")
out=run({kind="news",query="Sonic 4 release date"})
assert(out:find("Sonic 4") and not out:find("Sonic 3"))
feed=article("метрополитен")..article("машина")
assert(run({kind="news",query="метро"}):find("не удалось"))
-- Replay the false positive from the station without making live requests.
settings.diagnostics=true
logs,calls={},{}
now=now+5000
jarvis.json.decode=function(body)
  if body=="free" then return {results={{
    url="https://pathofexile.com/forum/fan",title="Announcements - Fan Art Competition Highlights #2 - Forum - Path of Exile",
    snippet="Our Fan Art competition, themed around the latest expansions in Path of Exile 1 and Path of Exile 2, is in full swing!"
  }}} end
  if body=="mwmbl" then return {results={{
    url="https://pathofexile.com/forum/notes",title="Path of Exile Patch Notes",content="Version details"
  }}} end
  return originalDecode(body)
end
out=run({query="site:pathofexile.com/forum Path of Exile 1 latest patch notes",kind="web",period="month"})
assert(#calls==3 and out:find("Version details") and not out:find("Fan Art"))
local trace=table.concat(logs," ")
assert(trace:find("focus=1") and trace:find("match=50%%") and trace:find("deferred=1"))
assert(not trace:find("Exile") and not trace:find("example.org"))
feed=article("музей истории выставками")..article("музей истории")..article("выставки картины")
out=run({kind="news",query="музей истории выставки",subject="музей истории"})
assert(out:find("выставками") and not out:find("картины") and not out:find("Example музей истории Example"))
feed=article("trains express tickets")..article("express train tickets")
out=run({kind="news",query="express train tickets",subject="express train"})
assert(out:find("express train tickets Example trains express tickets",1,true))
feed=article("Camera 15 battery life")..article("Camera 16 battery life")..article("Camera battery life")
out=run({kind="news",query="Camera 16 battery life"})
assert(out:find("Camera 16") and not out:find("Camera 15") and not out:find("Camera battery"))
-- Weak evidence must not hide a better result from the next provider.
local primary,secondary={},{}
jarvis.json.decode=function(body)
  if body=="free" then return {results=primary} end
  if body=="mwmbl" then return {results=secondary} end
  return originalDecode(body)
end
local function candidate(title,body,date)
  return {url="https://example.org/",title=title,snippet=body,content=body,published_at=date}
end
local function check(query,subject)
  now=now+5000
  calls={}
  return run({query=query,subject=subject})
end
settings.news=false
primary={candidate("Orion museum tickets","partial")}
secondary={candidate("Orion museum tickets prices hours","complete")}
out=check("Orion museum tickets prices hours","Orion museum")
assert(#calls==2 and out:find("complete") and not out:find("partial"))
primary={candidate("Studio battery life","unknown model"),candidate("Studio 3 battery life","wrong model")}
secondary={candidate("Studio 4 battery life","correct model")}
out=check("Studio 4 battery life","Studio 4")
assert(#calls==2 and out:find("correct model") and not out:find("wrong model"))
secondary={}
out=check("Studio 5 battery life","Studio 5")
assert(out:find("unknown model") and out:find("Слабое совпадение") and not out:find("wrong model"))
primary={candidate("Atlas report","old","2025-01-01"),candidate("Atlas report","no date")}
secondary={candidate("Atlas report","fresh","2026-12-12")}
out=check("Atlas latest report report site:example.org [search]Exclude unrelated text","Atlas")
assert(requestTitle(calls[1])=="Atlas latest report site:example.org")
assert(#calls==2 and out:find("fresh") and not out:find("no date"))
primary={}
for i=1,9 do primary[i]=candidate("Irrelevant","noise"..i) end
primary[10]=candidate("Aurora opening hours","last candidate")
out=check("Aurora opening hours Укажи только время","Aurora")
assert(out:find("last candidate") and #calls==1 and requestTitle(calls[1])=="Aurora opening hours")
check("one two three four five six seven eight nine ten eleven twelve site:example.org")
assert(requestTitle(calls[1])=="one two three four five six seven eight nine ten site:example.org")
local searchFetch=jarvis.fetch
local pageCalls={}
settings.read_pages=nil
settings.fast_pages=false
jarvis.fetch=function(url,opts)
  if opts.headers.Accept~="text/html" then return searchFetch(url,opts) end
  pageCalls[#pageCalls+1]=url
  if url:find("timeout",1,true) then error("timeout") end
  return {status=200,ok=true,body=[[
    <h1>Orion 7 Observatory</h1><meta property="article:published_time" content="2026-12-10">
    <script><p>Orion 7 fake launch 2025</p></script><p>Unrelated</p>
    <div class="content">Orion 7 launch on 11 December 2026</div>]]}
end
local encode=jarvis.json.encode
jarvis.json.encode=function(rows)
  local parts={encode(rows)}
  for _,row in ipairs(rows) do
    parts[#parts+1]=table.concat({row.page_title or "",row.paragraph or "",row.page_date or "",row.caution or ""}," ")
  end
  return table.concat(parts," ")
end
primary={}
for i,path in ipairs({"report?tracking=1","timeout","third","fourth"}) do
  primary[i]=candidate("Orion 7 launch","excerpt"..i)
  primary[i].url="https://www.nasa.gov/"..path
end
out=check("Orion 7 launch","Orion 7")
assert(#pageCalls==3 and pageCalls[1]=="https://www.nasa.gov/report")
assert(out:find("11 December 2026") and out:find("10.12.2026") and not out:find("fake") and out:find("excerpt2"))
settings.read_pages=false
out=check("Orion 7 launch","Orion 7")
assert(#pageCalls==3 and not out:find("11 December") and out:find("excerpt1"))
settings.read_pages=true
primary={candidate("Orion launch","first"),candidate("Orion launch details","second")}
primary[1].url="https://127.0.0.1/report"
primary[2].url="https://localhost/report"
out=check("Orion 8 latest launch","Orion 8")
assert(#pageCalls==3 and out:find("first") and out:find("second") and out:find("unverified_number+undated",1,true))
-- No per-site list. Exercise unrelated domains and internationalized suffixes.
pageCalls={}
primary={}
for i,host in ipairs({"journals.example.edu","shop.example.co.uk","xn--e1afmkfd.xn--p1ai"}) do
  primary[i]=candidate("Atlas weather","station"..i)
  primary[i].url="https://"..host.."/forecast#today"
end
out=check("Atlas weather","Atlas")
assert(#pageCalls==3 and pageCalls[1]=="https://journals.example.edu/forecast")
assert(pageCalls[2]=="https://shop.example.co.uk/forecast" and pageCalls[3]=="https://xn--e1afmkfd.xn--p1ai/forecast")
pageCalls={}
primary={}
for i,host in ipairs({"user@example.org","example.org:8080","[::1]","bad..org"}) do
  primary[i]=candidate("Atlas seasons","sample"..i)
  primary[i].url="https://"..host.."/article"
end
check("Atlas seasons","Atlas")
assert(#pageCalls==0)
settings.ddg=true
primary={}
html=[[<a class="result__a" href="//duckduckgo.com/l/?uddg=https%3A%2F%2Fjournal.example.ru%2Fscience&amp;rut=1">Science</a><a class="result__url">journal.example.ru</a><a class="result__snippet">Science</a>]]
check("Science","Science")
assert(#pageCalls==1 and pageCalls[1]=="https://journal.example.ru/science")
settings.fast_pages=nil
settings.ddg=false
pageCalls={}
primary={}
for i=1,3 do
  primary[i]=candidate("Orion 7 launch schedule","summary"..i)
  primary[i].url="https://example.org/flight"..i
end
out=check("Orion 7 launch schedule","Orion 7")
assert(#pageCalls==1 and out:find("11 December") and out:find("summary3"))
assert(check("Orion 7 launch schedule","Orion 7")==out and #calls==0 and #pageCalls==1)
local originalFetch=jarvis.fetch
local budget={}
jarvis.fetch=function(url,opts)
  if opts.headers.Accept=="text/html" then
    budget[#budget+1]=opts.timeout_ms
    now=now+opts.timeout_ms
    error("timeout")
  end
  return originalFetch(url,opts)
end
now=now+900000
out=check("Orion 7 launch schedule","Orion 7")
-- Fast mode allows a second page request (FAST_PAGE_LIMIT=2): after the first 1200ms
-- timeout the 3.2s stage budget is not exhausted yet, so a second attempt is made.
assert(out:find("summary1") and #budget==2 and budget[1]==1200 and budget[2]==1200)
assert(table.concat(logs):find("total_ms=2400",1,true))
jarvis.fetch=originalFetch
pageCalls={}
primary={
  candidate("Соник в кино дата выхода фильма","Премьера 20 февраля 2020 года","2021-04-06"),
  candidate("Соник в кино дата выхода фильма","Премьера 19 марта 2027 года","2025-01-21"),
  candidate("Соник в кино дата выхода фильма","March 19, 2027","2026-03-03")
}
for i,row in ipairs(primary) do row.url="https://source"..i..".org/movie" end
out=check("Соник в кино дата выхода следующего фильма","Соник в кино")
assert(not out:find("2020") and out:find("19 марта") and out:find("March 19") and #pageCalls==0)
assert(table.concat(logs):find("skipped=matching_dates",1,true))
primary={candidate("Atlas opening date","2027-03-12"),candidate("Atlas opening date","14.03.2027")}
primary[2].url="https://another.org/report"
check("Atlas next opening date","Atlas")
-- Conflicting dates: fast mode does not skip; both candidates are in fast limit (2).
assert(#pageCalls==2)
primary={candidate("Museum festival date","first","2026-12-10"),candidate("Museum festival date","second","2026-12-10")}
primary[2].url="https://another.org/festival"
check("Museum festival date","Museum")
assert(#pageCalls==4)
primary={candidate("Orion launch date","start 12 April 2027"),candidate("Orion launch date","launch 12.04.2027")}
primary[2].url="https://another.org/orion"
settings.fast_pages=false
check("Orion launch date","Orion")
assert(#pageCalls==6, "pageCalls="..#pageCalls)
-- New in 0.9.0: 20th-century dates in result text are recognized as evidence.
pageCalls={}
settings.fast_pages=nil
settings.read_pages=false
primary={candidate("Movie release date","Premiere 3 February 1994"),candidate("Movie release date","Premiere 3 February 1994 in the UK")}
primary[2].url="https://another.org/movie"
settings.fast_pages=false
out=check("Movie next release date","Movie")
assert(out:find("1994") and out:find("Premiere"))
-- Non-table handler argument must not crash.
assert(run(42):find("Уточни"))
-- "latest next" combines both future-event and recency ranking when no date is given in text.
settings.read_pages=false
settings.fast_pages=nil
primary={candidate("Atlantis report","no date but last"),candidate("Atlantis report","dated","2025-01-01")}
primary[2].url="https://another.org/report"
out=check("Atlantis latest next report","Atlantis")
assert(out:find("last") or out:find("dated"))
-- Priority Википедия with wiki disabled still falls back to web providers.
settings.read_pages=false
settings.priority="Википедия"
settings.wiki=false
primary={candidate("Zephyr fact","web answer")}
out=check("Zephyr fact","Zephyr")
assert(out:find("web answer"))
settings.wiki=true

-- A priority is a preference, even if Google News is disabled or has no hits.
settings.priority="Google Новости"
settings.freeserp,settings.mwmbl,settings.wiki,settings.ddg=true,true,false,false
settings.news=false
primary={candidate("Nebula launch","fallback free")}
assert(check("Nebula launch","Nebula"):find("fallback free") and #calls==1)
settings.news=true
feed="<rss></rss>"
primary={candidate("Nimbus launch","second fallback")}
assert(check("Nimbus launch","Nimbus"):find("second fallback") and #calls==2)
assert(calls[1]:find("news.google.com",1,true) and calls[2]:find("freeserp.ai",1,true))
calls={}
run({kind="news",query="Nimbus launch"})
assert(#calls==1 and calls[1]:find("news.google.com",1,true))

-- Search up to five candidates per language, but return at most two.
settings.priority="Википедия"
settings.wiki=true
local decodeBefore=jarvis.json.decode
jarvis.json.decode=function(body)
  if body~="wiki" then return decodeBefore(body) end
  local pages={}
  for i=1,5 do
    pages[i]={title=i<=2 and "Irrelevant" or "Quasar exhibit",excerpt="detail"..i}
  end
  return {pages=pages}
end
out=check("Quasar exhibit","Quasar")
assert(calls[1]:find("limit=5",1,true))
assert(out:find("detail3") and out:find("detail4") and not out:find("detail5"))
jarvis.json.decode=decodeBefore

-- Simulate elapsed time, including a partial final timeout and YaJarvis' 1 s minimum.
settings.priority="FreeSerp"
settings.ddg=true
local timeouts={}
jarvis.fetch=function(url,opts)
  timeouts[#timeouts+1]=opts.timeout_ms
  now=now+opts.timeout_ms
  error("timeout")
end
check("Комета Comet orbit","Comet")
assert(table.concat(timeouts,",")=="3500,3500,3500,3500",table.concat(timeouts,","))
timeouts={}
jarvis.fetch=function(url,opts)
  timeouts[#timeouts+1]=opts.timeout_ms
  now=now+(#timeouts==1 and 2000 or opts.timeout_ms)
  error("timeout")
end
check("Комета Meteor orbit","Meteor")
assert(table.concat(timeouts,",")=="3500,3500,3500,3500,1500",table.concat(timeouts,","))

-- Slow pages cannot consume more than the remaining search budget.
settings.read_pages=true
settings.fast_pages=false
primary={candidate("Cosmos timeline","first"),candidate("Cosmos timeline","second")}
primary[2].url="https://another.org/cosmos"
local pageTimeouts={}
jarvis.fetch=function(url,opts)
  if opts.headers.Accept=="text/html" then
    pageTimeouts[#pageTimeouts+1]=opts.timeout_ms
    now=now+opts.timeout_ms
    error("timeout")
  end
  now=now+12700 -- simulate other time spent in the host
  return {ok=true,body="free"}
end
check("Cosmos timeline","Cosmos")
assert(#pageTimeouts==1 and pageTimeouts[1]==1300)
-- 1.0: exercise the default mode with deterministic provider and page responses.
do
  local cfg={wiki=false,news=false,ddg=false,read_pages=false}
  jarvis.settings=cfg
  local pages,results,requests,seenRows
  jarvis.json.encode=function(rows) seenRows=rows return "results" end
  jarvis.json.decode=function(body)
    if body=="broken" then error("bad JSON") end
    return results[body]
  end
  jarvis.fetch=function(url,opts)
    requests[#requests+1]=url
    local host=url:match("^https://([^/]+)")
    if pages[host]=="timeout" then error("timeout") end
    return {ok=true,status=200,body=pages[host] or host}
  end
  local search=dofile("main.lua").tools[1].handler
  local function reset()
    now=now+6000
    pages,results,requests,seenRows={},{},{},{}
    results["freeserp.ai"]={results={}}
    results["api.mwmbl.org"]={results={}}
  end
  local function hit(host,title,excerpt)
    local c=candidate(title,excerpt)
    c.url="https://"..host.."/article"
    return c
  end
  local function lookup(query,subject,alt)
    return search({query=query,subject=subject,alternate=alt})
  end
  for _,case in ipairs({
    {"москва метро история","история москвы"},
    {"москва метро история","москва метро часы работы"},
    {"ошибка 503 nginx","ошибка 404 nginx"},
    {"олимпиада 2026 расписание","олимпиада 2024 расписание"},
    {"Python 3.12 release","Python 3.11 release"},
    {"айфон шестнадцать цена","iphone 15 цена"},
    {"atlas report site:example.org","atlas report"}
  }) do
    reset()
    results["freeserp.ai"].results={hit("example.org.fake.com",case[2],"wrong")}
    assert(lookup(case[1]):find("не удалось"),case[1])
  end
  reset()
  results["freeserp.ai"].results={hit("a.org","atlas report","one")}
  results["api.mwmbl.org"].results={hit("a.org","atlas report","repeated"),hit("b.org","atlas report","two")}
  lookup("atlas report")
  assert(#requests==2 and #seenRows==2 and seenRows[2].source=="b.org")
  lookup("atlas report")
  assert(#requests==2)
  now=now+1000
  seenRows={}
  cfg.mwmbl=false
  lookup("atlas report")
  assert(#seenRows==1 and seenRows[1].source=="a.org")
  cfg.mwmbl=true
  reset()
  results["freeserp.ai"].results={hit("a.org","nova report","one"),hit("b.org","nova report","two")}
  lookup("nova report")
  assert(#requests==1 and #seenRows==2)
  cfg.mode="Глубокий"
  reset()
  results["freeserp.ai"].results={hit("a.org","nova report","one"),hit("b.org","nova report","two")}
  lookup("nova report")
  assert(#requests==2)
  cfg.mode=nil
  reset()
  results["api.mwmbl.org"].results={hit("example.org","Sonic 4 release date","premiere")}
  lookup("соник 4 дата выхода site:example.org","соник 4","Sonic 4 release date")
  assert(requestTitle(requests[2])=="Sonic 4 release date site:example.org" and seenRows[1].alternative)
  reset()
  results["api.mwmbl.org"].results={hit("a.org","gagarin полет","cosmos")}
  lookup("гагарин полет","гагарин")
  assert(requestTitle(requests[2])=="gagarin полет" and seenRows[1].excerpt=="cosmos")
  reset()
  lookup("как работает музей","музей")
  assert(requestTitle(requests[2])=="работает музей")
  cfg.read_pages=true
  for i,block in ipairs({
    "<p>цена доставки 2026 года</p>",
    "<table><tr><td>iphone 16</td><td>цена 500</td></tr></table>",
    "<li>iphone 16 цена 500</li>",
    "<p>iphone 16</p><p>цена 500</p>",
    '<script type="application/ld+json">product</script>'
  }) do
    reset()
    results.product={name="iphone 16",offers={price=500,priceCurrency="RUB"}}
    results["freeserp.ai"].results={hit("phone.org","iphone 16 цена","phone")}
    pages["phone.org"]=block
    now=now+910000
    lookup("iphone 16 цена","iphone 16")
    if i==1 then assert(not seenRows[1].paragraph)
    else assert(seenRows[1].paragraph:find("500"),i) end
  end
  cfg.read_pages=false
  reset()
  results["api.github.com"]={tag_name="v2.0",published_at="2026-12-10"}
  lookup("github user/repo релиз")
  assert(#requests==1 and seenRows[1].excerpt:find("v2.0",1,true))
  reset()
  results["api.coingecko.com"]={bitcoin={usd=123,last_updated_at=now//1000}}
  lookup("курс биткоина")
  assert(#requests==1 and seenRows[1].excerpt:find("123 USD"))
  reset()
  results["www.cbr-xml-daily.ru"]={Date="2026-12-12",Valute={USD={Nominal=1,Value=80}}}
  lookup("курс доллара")
  assert(#requests==1 and seenRows[1].excerpt:find("80 RUB"))
  reset()
  results["store.steampowered.com"]={items={{name="Portal 2",type="app",id=620,price={currency="RUB",final=8900}}}}
  lookup("Portal 2 цена steam","Portal 2")
  assert(#requests==1 and seenRows[1].excerpt:find("89.00 RUB",1,true))
  reset()
  results["api.tvmaze.com"]={name="Sherlock",premiered="2010-07-25",status="Ended"}
  lookup("Sherlock сериал","Sherlock")
  assert(seenRows[1].excerpt:find("25.07.2010",1,true))
  reset()
  results["www.wikidata.org"]={search={{label="Interstellar",description="2014 film",id="Q123"}}}
  lookup("Interstellar фильм","Interstellar")
  assert(seenRows[1].excerpt:find("2014 film"))
  for i,body in ipairs({"timeout","broken","empty"}) do
    reset()
    pages["api.github.com"]=body
    results["freeserp.ai"].results={hit("a.org","github test/repo"..i.." релиз","web")}
    lookup("github test/repo"..i.." релиз")
    assert(seenRows[1].excerpt=="web")
  end
  reset()
  reset()
  results["freeserp.ai"].results={hit("a.org","atlas opening date","2027-01-02"),hit("b.org","atlas opening date","2027-01-03")}
  assert(lookup("atlas opening date"):find("Даты расходятся") and #requests==2)
  reset()
  lookup("github user/repo релиз site:github.com")
  assert(requests[1]:find("freeserp.ai",1,true))
  reset()
  lookup("atlas 2026 report",nil,"atlas 2024 report")
  assert(requestTitle(requests[2])=="atlas 2026 report")
  reset()
  cfg.specialized=false
  lookup("курс евро")
  assert(requests[1]:find("freeserp.ai",1,true))
end
print("OK")
