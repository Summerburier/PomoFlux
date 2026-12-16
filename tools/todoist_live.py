"""Opt-in live Todoist acceptance test. Creates and removes one disposable task."""
import ctypes,os,tempfile,json,requests,uuid,sys,getpass,subprocess
if len(sys.argv)==1:
 with tempfile.TemporaryDirectory() as tmp:
  # The native SQLite connection is released when the child exits.
  result=subprocess.run([sys.executable,__file__,'dist/PomoFlux/pomoflux_core.dll'],env=dict(os.environ,LOCALAPPDATA=tmp))
 sys.exit(result.returncode)
assert 'tmp' in os.path.basename(os.environ['LOCALAPPDATA'])
dll=ctypes.CDLL(os.path.abspath(sys.argv[1]))
dll.invoke.restype=ctypes.c_void_p
dll.release.argtypes=[ctypes.c_void_p]
def core(op,**kw):
 p=dll.invoke(json.dumps(dict(op=op,**kw)).encode())
 v=json.loads(ctypes.string_at(p));dll.release(p)
 assert 'error' not in v,v.get('error')
 return v
secret=getpass.getpass('Todoist API Token (one temporary task will be created and removed): ').strip()
s=requests.Session()
s.headers.update(Authorization='Bearer '+secret)
def api(method,path,**kw):
 r=s.request(method,'https://api.todoist.com/api/v1/tasks'+path,timeout=20,**kw)
 print(method,'HTTP',r.status_code,flush=True)
 if not r.ok:raise RuntimeError('HTTP '+str(r.status_code))
 return r.json() if r.content else None
def pull():
 state=core('load')
 out=core('sync',token=secret,queue=state['queue'])
 state=core('merge',tasks=out['tasks'])
 assert not state['queue']
 return next((t for t in state['tasks'] if t['id']==tid),None)
title='PomoFlux sync check '+uuid.uuid4().hex[:8]
tid=api('POST','',json={'content':title})['id']
path='/'+tid
try:
 assert pull()['title']==title
 print('inbound create OK',flush=True)
 api('POST',path,json={'content':title+' edited'})
 assert pull()['title']==title+' edited'
 print('inbound edit OK',flush=True)
 for done in [True,False]:
  core('toggle',id=tid)
  local=pull()
  remote=api('GET',path)
  assert remote.get('checked',remote.get('is_completed'))==done and local['done']==done
  print('outbound',done,'OK',flush=True)
 api('POST',path+'/close')
 t=pull()
 assert t and t['done']
 print('inbound complete OK',flush=True)
 api('POST',path+'/reopen')
 assert pull()['done']==False
 print('inbound reopen OK',flush=True)
finally:
 api('DELETE',path)
 print('cleanup OK',flush=True)
assert pull()==None
print('inbound deletion OK',flush=True)
