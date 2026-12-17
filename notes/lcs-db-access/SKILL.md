---
name: lcs-db-access
description: Given an LCS environment URL (lcs.dynamics.com/V2/EnvironmentDetailsV3New/... or EnvironmentHistory/...), add the user's IP address to the environment's SQL firewall, request a just-in-time database login, and return the connection details with the date of the last database refresh. Use when the user pastes an LCS link and asks for database access, a SQL login or a firewall rule for a D365 F&O sandbox.
---

# LCS just-in-time database access

Calls the functions of the LCS environment page (`environmentData.*`) in the user's signed-in browser instead of clicking. About a minute from start to end.

## Settings

| Setting | Value |
|---|---|
| Firewall rule name | `<RULE-NAME>` |
| Public IP address | `<IP>` |
| Browser profile signed in to LCS | `<PROFILE>` |
| Reason | `PerformanceTuningForAX` (*Performance tuning for AX (write to AX)*) |

When a value is missing, ask the user. Don't look the IP address up with an outside service.

## Rules

- Only for an environment whose link the user gave, and only when they asked for access. Never for production.
- The login and password go into the reply and nowhere else: not into files, memory, tickets or chats.
- The login can write. Run only `SELECT` unless the user asks for a change.
- When LCS refuses a request, report its message and stop.

## Steps

1. **Browser.** Use Claude in Chrome, in the profile from *Settings*; the built-in browser isn't signed in to LCS. When several browsers are connected and you can't tell which is the right one, ask.
2. **Take two values from the URL:** the project id `P` (the number after `/V2/<PageName>/`) and the environment id `E` (`EnvironmentId=`).
3. **Open the details page,** in an existing LCS tab if there is one:
   `https://lcs.dynamics.com/V2/EnvironmentDetailsV3New/<P>?EnvironmentId=<E>&IsCloudEnvironment=true&IsDiagnosticsEnabledEnvironment=false`
4. **Run the script** with the browser's JavaScript tool, with the values filled in. It adds the firewall rule only when the IP address has none, requests the login, waits up to 35 s for it, and finds the last completed *Refresh database*. Don't build a `Key=Value;` connection string inside the page: the browser extension blocks such output.
5. **If the status is `waiting`, or `fw`, `jit` or `refresh` hasn't settled,** run the poll snippet until it has, usually once or twice. One call must stay under 45 s.
6. **Reply** with the server, database, user, password and expiry in local time, the SSMS connection string (`Data Source=<server>;Initial Catalog=<db>;User ID=<user>;Password=<pass>;Encrypt=True;TrustServerCertificate=False;Connect Timeout=30`), the firewall result, and the source and age of the last refresh. The database name, and sometimes the server, changes with every refresh: never reuse an earlier answer.

## Script

```js
const P=<PROJECT-ID>, E='<ENV-GUID>', IP='<IP>', NAME='<RULE-NAME>',
      REASON='PerformanceTuningForAX', DETAILS='Performance tuning';
const sleep=ms=>new Promise(r=>setTimeout(r,ms)), t0=Date.now();
const S=window.__lcs={fw:'pending',jit:'pending',P,E};
const creds=async()=>((await (await fetch(`/ServiceFabricDeployment/GetEnvironmentDetails/${P}/?environmentId=${E}&_=${Date.now()}`,
  {credentials:'include',headers:{'X-Requested-With':'XMLHttpRequest'}})).json()).Data.SqlAzureCredentials||[]);
const wrap=d=>new Promise((res,rej)=>{d.done(res).fail(rej);setTimeout(()=>rej('timeout'),15000)});
while(!(window.environmentData&&environmentData.RequestJITAccessByEnvironmentType)&&Date.now()-t0<15000) await sleep(1000);
if(!window.environmentData) throw 'page JS not loaded yet - rerun this script';
{
  const rules=((await wrap(environmentData.GetNetworkSecurityGroup(P,E,true)))||{}).Rules||[];
  const mine=rules.find(r=>r.IpOrCidr===IP && r.Service==='AzureSQL');
  if(mine){ S.fw=`already allowed by rule ${mine.Name}, expires ${mine.Expiration}`; }
  else {
    const hhmm=new Date().toTimeString().slice(0,5).replace(':','');
    const name=rules.some(r=>r.Name===NAME)?`${NAME}-${hhmm}`:NAME;
    environmentData.AddNetworkSecurityRule(P,{lcsEnvironmentId:E,newRuleName:name,newRuleIpOrCidr:IP,newRuleService:'AzureSQL'},true)
      .done(()=>S.fw=`added rule ${name} (${IP}), expires in 8 h`).fail(m=>S.fw='FAILED: '+m);
  }
  S.baseline=(await creds()).map(c=>c.UserName);
  environmentData.RequestJITAccessByEnvironmentType(P,E,REASON,DETAILS,3)
    .done(()=>S.jit='requested').fail(m=>S.jit='FAILED: '+m);
}
// ---- last completed Refresh database (source env + created date); dates from LCS are UTC ----
S.refresh='pending';
const H={credentials:'include',headers:{'X-Requested-With':'XMLHttpRequest'}};
const isRefresh=x=>x.ActionType==='Refresh database'&&x.ActionStatusText==='Completed';
const refreshInfo=async a=>{ if(!a){S.refresh='no completed refresh in history';return;}
  const m=(await (await fetch(`/Environment/GetDatabaseMovementHistoryDetails/${P}/?lcsEnvironmentActionHistoryId=${a.Id}&_=${Date.now()}`,H)).json()).Data;
  S.refresh={source:m.SourceEnvironment,target:m.TargetEnvironment,createdLocal:new Date(m.CreatedDate+' UTC').toLocaleString(),createdUtc:m.CreatedDate,
    ageHours:Math.round((Date.now()-new Date(m.CreatedDate+' UTC'))/36e5*10)/10};};
try{
  const rows=(await (await fetch(`/Environment/GetEnvironmentHistoryDetails/${P}?environmentId=${E}&_=${Date.now()}`,H)).json()).Data.Results||[];
  const hit=rows.find(isRefresh);
  if(hit) await refreshInfo(hit);
  else { S.refresh='searching full history (~70 s)';
    fetch(`/Environment/GetExportToExcelEnvironmentHistoryDetails/${P}/?environmentId=${E}&_=${Date.now()}`,H).then(r=>r.json())
      .then(j=>refreshInfo((j.Data||[]).find(isRefresh))).catch(e=>S.refresh='FAILED: '+e); }
}catch(e){S.refresh='FAILED: '+e}
// ---- same body as the poll snippet ----
const fmt=c=>{const [server,db]=c.InstanceName.split('\\');
  return {server,db,user:c.UserName,pass:c.Password,
    expiresLocal:new Date(c.PasswordExpiryTime+' UTC').toLocaleString(), expiresUtc:c.PasswordExpiryTime};};
while(Date.now()-t0<35000){ const n=(await creds()).filter(c=>!S.baseline.includes(c.UserName));
  if(n.length){S.creds=fmt(n[0]);break;} if(S.jit.startsWith('FAILED'))break; await sleep(3000);}
await sleep(0); JSON.stringify({status:S.creds?'done':(S.jit.startsWith('FAILED')?'jit failed':'waiting'),fw:S.fw,jit:S.jit,refresh:S.refresh,...S.creds},null,1)
```

## Poll snippet

```js
const S=window.__lcs, t0=Date.now(), sleep=ms=>new Promise(r=>setTimeout(r,ms));
const creds=async()=>((await (await fetch(`/ServiceFabricDeployment/GetEnvironmentDetails/${S.P}/?environmentId=${S.E}&_=${Date.now()}`,
  {credentials:'include',headers:{'X-Requested-With':'XMLHttpRequest'}})).json()).Data.SqlAzureCredentials||[]);
const fmt=c=>{const [server,db]=c.InstanceName.split('\\');
  return {server,db,user:c.UserName,pass:c.Password,
    expiresLocal:new Date(c.PasswordExpiryTime+' UTC').toLocaleString(), expiresUtc:c.PasswordExpiryTime};};
const busy=()=>!S.creds||S.fw==='pending'||S.jit==='pending'||S.refresh==='pending'||String(S.refresh).startsWith('searching');
while(busy() && Date.now()-t0<35000){ if(!S.creds){ const n=(await creds()).filter(c=>!S.baseline.includes(c.UserName));
  if(n.length)S.creds=fmt(n[0]); } await sleep(3000);}
JSON.stringify({status:S.creds?'done':'waiting',fw:S.fw,jit:S.jit,refresh:S.refresh,...S.creds},null,1)
```

## Troubleshooting

- **The JavaScript tool times out** while the page still loads (30 to 40 s): run the same call again.
- **`page JS not loaded yet`:** the navigation hasn't finished. Run the script again.
- **`fw` stays `pending`:** adding a rule takes up to a minute. The poll snippet shows the final value.
- **`jit` failed:** often the environment isn't in the state *Deployed* (it is being serviced). Tell the user, and try again when it is.
- **No new login after about 3 minutes** although the request succeeded: show the newest login by `PasswordExpiryTime`.
- **Refresh older than the last 20 history rows:** the script reads the full history export in the background, which takes about a minute. Database imports aren't counted as a refresh.

**In the LCS pages,** when the functions have changed: *Maintain > Enable access > +*, service `AzureSQL`, name and IP address, *Confirm*. Then *Database accounts*: the reason, the details, *Request access*. The login appears there after 1 to 3 minutes.
