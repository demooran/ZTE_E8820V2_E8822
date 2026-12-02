module("luci.controller.wizard",package.seeall)
local t=luci.model.uci.cursor()
local e=require"luci.http"
function index()
entry({"admin","network","wizard"},call("wizard","default"),_(),1).dependent=false
end
function landing_page()
local t=t:get("wizard","default","landing_page")
if(luci.sys.call("pgrep routergo >/dev/null")==0 and t=="routerdog")then
e.redirect(luci.dispatcher.build_url("admin","routerdog"));
elseif luci.sys.call("pgrep quickstart >/dev/null")==0 then
if t=="nas"then
e.redirect(luci.dispatcher.build_url("admin","istorex","nas"));
elseif t=="next-nas"then
e.redirect(luci.dispatcher.build_url("admin","istorex","next-nas"));
elseif t=="router"then
e.redirect(luci.dispatcher.build_url("admin","istorex","router"));
else
e.redirect(luci.dispatcher.build_url("admin","quickstart"));
end
else
e.redirect(luci.dispatcher.build_url("admin","status"))
end
end
