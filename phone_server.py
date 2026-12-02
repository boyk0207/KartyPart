#!/usr/bin/env python3
"""Local Wi-Fi phone controller. Standard library; qrcode optional for QR PNG."""
from http.server import ThreadingHTTPServer, BaseHTTPRequestHandler
from urllib.parse import parse_qs, urlparse
from pathlib import Path
import json, socket, threading, time, secrets, io, html

PORT=8765
UDP_PORT=9876
ROOM=secrets.token_hex(2).upper()
clients={}
sessions={}
slots={}
reserved_at={}  # player -> join timestamp (even before first input)
DISCONNECT_TIMEOUT=5.0
lock=threading.Lock()
udp=socket.socket(socket.AF_INET,socket.SOCK_DGRAM)
HOST_HTML="""<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1"><style>body{background:#101827;color:white;font:20px system-ui;text-align:center;margin:24px}img{background:white;padding:12px;width:240px;height:240px}a{color:#8ed7ff}.grid{display:flex;justify-content:center;gap:16px;flex-wrap:wrap}.card{background:#263850;padding:18px;border-radius:14px;min-width:150px}</style></head><body><h1>KART PARTY · LOBBY</h1><p>Room {room} · Same Wi-Fi required</p><img src="/qr"><p>All players scan this ONE QR</p><p><a href="{join}">{join}</a></p><div class="grid">{cards}</div><script>setInterval(async()=>{{try{{let s=await(await fetch('/status')).json();for(let i=0;i<4;i++)document.getElementById('p'+i).textContent=s.connected.includes(i)?'Connected':'Waiting'}}catch(e){{}}}},750)</script></body></html>"""
PHONE_HTML="""<!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1,maximum-scale=1,user-scalable=no"><style>*{{box-sizing:border-box;touch-action:none;user-select:none}}body{{margin:0;background:linear-gradient(#087fc8,#03578e);color:white;font:18px system-ui;text-align:center;overflow:hidden}}header{{height:20vh;padding:6px}}h2{{margin:0}}.pad{{height:78vh;display:grid;grid-template-columns:1fr .75fr 1fr;gap:2vw;padding:0 3vw;align-items:center}}button{{height:68vh;border:6px solid #07334d;border-radius:25px;background:#078ed7;color:white;font-size:clamp(22px,5vw,50px);font-weight:900}}button.use{{height:53vh}}button.down{{background:#53dfac;color:#102538}}@media(orientation:portrait){{body:before{{content:'Rotate your phone sideways';position:absolute;inset:0;background:#102538;z-index:10;display:grid;place-items:center;font-size:25px}}}}</style></head><body><header><h2>PLAYER {player}</h2><div id="status">Connecting...</div><small>LEFT + RIGHT = BRAKE · AUTO DRIVE</small></header><div class="pad"><button data-key="left">LEFT</button><button class="use" data-key="item">USE</button><button data-key="right">RIGHT</button></div><script>const state={{left:false,right:false,item:false}};const token={token_json};for(let el of document.querySelectorAll('button')){{let k=el.dataset.key;let set=v=>{{state[k]=v;el.classList.toggle('down',v);send()}};el.addEventListener('pointerdown',e=>{{e.preventDefault();el.setPointerCapture(e.pointerId);set(true)}});for(let ev of ['pointerup','pointercancel','lostpointercapture'])el.addEventListener(ev,e=>{{e.preventDefault();set(false)}})}}async function send(){{try{{let r=await fetch('/input?room={room}',{{method:'POST',headers:{{'Content-Type':'application/json','X-Controller-Token':token}},body:JSON.stringify(state)}});if(!r.ok)throw Error();document.getElementById('status').textContent='Connected'}}catch(e){{document.getElementById('status').textContent='Disconnected · Scan QR again'}}}}setInterval(send,100);addEventListener('blur',()=>{{for(let k in state)state[k]=false;send()}});send()</script></body></html>"""
def cleanup_disconnected():
    """Release inactive slots so the lowest free player number can be reused."""
    now=time.monotonic()
    with lock:
        expired=[]
        for player,token in list(slots.items()):
            last_seen=clients.get(player,reserved_at.get(player,now))
            if now-last_seen>DISCONNECT_TIMEOUT:
                expired.append(player)
        for player in expired:
            token=slots.pop(player,None)
            if token is not None:
                sessions.pop(token,None)
            clients.pop(player,None)
            reserved_at.pop(player,None)
            print(f"Player {player+1} disconnected; slot released",flush=True)

def local_ip():
    s=socket.socket(socket.AF_INET,socket.SOCK_DGRAM)
    try:
        s.connect(("192.0.2.1",80))
        return s.getsockname()[0]
    except OSError:
        return "127.0.0.1"
    finally:s.close()
IP=local_ip()
class Handler(BaseHTTPRequestHandler):
    def send_bytes(self,data,kind="text/html; charset=utf-8",status=200,cookie=None):
        self.send_response(status);self.send_header("Content-Type",kind)
        self.send_header("Cache-Control","no-store")
        if cookie:self.send_header("Set-Cookie",cookie)
        self.send_header("Content-Length",str(len(data)));self.end_headers();self.wfile.write(data)
    def do_GET(self):
        u=urlparse(self.path)
        if u.path=="/host":
            cards=''.join(f'<div class="card">Player {i+1}<p id="p{i}">Waiting</p></div>' for i in range(4))
            return self.send_bytes(HOST_HTML.replace("{room}", ROOM).replace("{cards}", cards).replace("{join}", f"http://{IP}:{PORT}/join?room={ROOM}").replace("{{", "{").replace("}}", "}").encode())
        if u.path=="/qr":
            try:
                import qrcode
                img=qrcode.make(f"http://{IP}:{PORT}/join?room={ROOM}")
                out=io.BytesIO();img.save(out,format="PNG")
                return self.send_bytes(out.getvalue(),"image/png")
            except ImportError:return self.send_bytes(b"Install qrcode[pil]","text/plain",503)
        if u.path=="/status":
            cleanup_disconnected()
            with lock:connected=[i for i,t in clients.items() if time.monotonic()-t<2]
            return self.send_bytes(json.dumps({"connected":connected,"room":ROOM,"url":f"http://{IP}:{PORT}/join?room={ROOM}"}).encode(),"application/json")
        if u.path=="/join" and parse_qs(u.query).get("room",[""])[0]==ROOM:
            cleanup_disconnected()
            token=None
            for part in self.headers.get("Cookie","").split(";"):
                if part.strip().startswith("kart_session="):token=part.strip().split("=",1)[1]
            with lock:
                if token not in sessions:
                    free=next((i for i in range(4) if i not in slots),None)
                    if free is None:return self.send_bytes(b"Lobby full. Restart server to reset.","text/plain",409)
                    token=secrets.token_urlsafe(24);sessions[token]=free;slots[free]=token;reserved_at[free]=time.monotonic()
                player=sessions[token]
            return self.send_bytes(PHONE_HTML.format(player=player+1,room=ROOM,token_json=json.dumps(token)).encode(),cookie=f"kart_session={token}; Path=/; SameSite=Lax; HttpOnly")
        return self.send_bytes(b"Open /host on PC","text/plain",404)
    def do_POST(self):
        u=urlparse(self.path);token=self.headers.get("X-Controller-Token","")
        if parse_qs(u.query).get("room",[""])[0]!=ROOM:
            return self.send_bytes(b"Invalid room","text/plain",403)
        cleanup_disconnected()
        with lock:
            i=sessions.get(token)
        if i is None:
            return self.send_bytes(b"Session expired. Scan QR again.","text/plain",403)
        if u.path=="/leave":
            with lock:
                if sessions.get(token)==i:
                    sessions.pop(token,None);slots.pop(i,None);clients.pop(i,None);reserved_at.pop(i,None)
            return self.send_bytes(b"Left lobby","text/plain")
        if u.path!="/input":
            return self.send_bytes(b"Invalid endpoint","text/plain",404)
        try:obj=json.loads(self.rfile.read(min(int(self.headers.get("Content-Length",0)),1024)))
        except (ValueError,TypeError):obj={}
        left=obj.get("left") is True;right=obj.get("right") is True
        state={"player":i,"left":left,"right":right,"gas":not(left and right),"brake":left and right,"item":obj.get("item") is True}
        udp.sendto(json.dumps(state).encode(),("127.0.0.1",UDP_PORT))
        with lock:
            if sessions.get(token)!=i:
                return self.send_bytes(b"Session expired","text/plain",403)
            clients[i]=time.monotonic()
        return self.send_bytes(b"ok","text/plain")
    def log_message(self,fmt,*args):pass
if __name__=="__main__":
    print(f"KartParty Room: {ROOM}")
    print(f"Godot Main Menu will show QR. Browser fallback: http://localhost:{PORT}/host")
    print(f"Phone Wi-Fi address: http://{IP}:{PORT}/host")
    ThreadingHTTPServer(("0.0.0.0",PORT),Handler).serve_forever()
