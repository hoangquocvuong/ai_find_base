"""Enable the iOS client on an existing Search Worker source file."""
from pathlib import Path
import sys

from BASECOC_REMOVE_SNAP import replace_once, web

path = Path(sys.argv[1])
original = path.read_bytes()
encoding = 'utf-8-sig' if original.startswith(b'\xef\xbb\xbf') else 'utf-8'
source = original.decode(encoding)
crlf = '\r\n' in source
source = source.replace('\r\n', '\n')
if 'getUserMedia' in source:
    source = web(source)

anchor = 'const onAndroid=document.documentElement.dataset.android'
source = replace_once(source, anchor, '''const onIOS=document.documentElement.dataset.ios==='on';
if(onIOS){
 $('googleLogin').textContent='Sign in with Google';
 $('googleLogin').onclick=()=>{
  if(window.BasecocIOS)window.BasecocIOS.postMessage('login');
 };
 window.basecocIOSCompleteSignIn=async credential=>{
  const quota=$('quota');
  quota.textContent='Verifying Google account…';
  try{
   const response=await fetch('/api/login',{
    method:'POST',credentials:'same-origin',
    headers:{'Content-Type':'application/json'},
    body:JSON.stringify({credential})
   });
   if(!response.ok)throw Error('Sign-in failed. Please try again.');
   await refreshAccount();
   if(!signedIn)throw Error('Could not start your session.');
   if($('loginDialog').open)$('loginDialog').close();
   if(selected&&autoPending&&!searchBusy)$('search').click();
  }catch(error){quota.textContent=error.message}
 };
}
''' + anchor)

anchor = '  if (isAndroid) surfacedPage'
source = replace_once(source, anchor, '''  const isIOS = /\\bBasecocIOS\\/1\\b/.test(req.headers.get("User-Agent") || "");
  if (isIOS) {
    surfacedPage = surfacedPage.replace('<html lang="en"', '<html lang="en" data-ios="on"')
      .replace('data-payments="on"', 'data-payments="off"')
      .replace('data-premium="on"', 'data-premium="off"')
      .replace(/<script src="https:\\/\\/accounts.google.com\\/gsi\\/client" async onload="initGoogle\\(\\)"><\\/script>/, "");
  }
''' + anchor)

anchor = '  if (isAndroid && (u.pathname === "/api/checkout"'
source = replace_once(source, anchor, '''  if (isIOS && (u.pathname === "/api/checkout" || u.pathname.startsWith("/api/receipt/"))) {
    return out("Purchases are unavailable in this iOS build", 403);
  }
''' + anchor)

backup = path.with_name(path.name + '.before-ios')
with backup.open('xb') as output:
    output.write(original)
path.write_bytes((source.replace('\n', '\r\n') if crlf else source).encode(encoding))
print('BASECOC_IOS_WORKER_READY')
