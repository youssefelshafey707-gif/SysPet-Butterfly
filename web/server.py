#!/usr/bin/env python3
import csv, json, os
from datetime import datetime, timezone, timedelta
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler
from pathlib import Path
DATA = Path(os.getenv('DATA_DIR', '/data'))
WEB = Path('/app')
class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs): super().__init__(*args, directory=str(WEB), **kwargs)
    def do_GET(self):
        if self.path.startswith('/api/status'):
            self.send_json(self.status_data()); return
        if self.path.startswith('/api/history'):
            self.send_json(self.history_data()); return
        if self.path.startswith('/api/alerts'):
            p=DATA/'alerts.log'; self.send_json({'alerts':p.read_text(errors='replace').splitlines()[-5:] if p.exists() else []}); return
        return super().do_GET()
    def send_json(self, obj):
        raw=json.dumps(obj).encode(); self.send_response(200); self.send_header('Content-Type','application/json'); self.send_header('Cache-Control','no-store'); self.send_header('Content-Length',str(len(raw))); self.end_headers(); self.wfile.write(raw)
    def history_data(self):
        p=DATA/'history.csv'
        if not p.exists(): return {'rows':[]}
        with p.open(newline='') as f: rows=list(csv.DictReader(f))[-60:]
        return {'rows':rows}
    def status_data(self):
        rows=self.history_data()['rows']; latest=rows[-1] if rows else {}
        prediction={}
        try: prediction=json.loads((DATA/'prediction.json').read_text())
        except Exception: prediction={'status':'pending','risk':False,'reason':'Waiting for prediction.'}
        alerts=[]; p=DATA/'alerts.log'
        if p.exists(): alerts=p.read_text(errors='replace').splitlines()[-5:]
        mood, sentence = self.mood(latest, prediction, alerts, self.history_data()['rows'])
        return {'latest':latest,'prediction':prediction,'alerts':alerts,'mood':mood,'sentence':sentence}
    def mood(self, r, pred, alerts, rows=None):
        # Ignore the known dashboard listener false positive for mood selection.
        # Keep the original event in alerts.log and the dashboard alert history.
        now = datetime.now(timezone.utc)
        scared_window = timedelta(minutes=5)
        security_alerts = []

        for alert in alerts:
            if ' | SECURITY | ' not in alert:
                continue
            if 'new-listener:0.0.0.0:8080' in alert:
                continue

            try:
                timestamp = datetime.fromisoformat(
                    alert.split(' | ', 1)[0].replace('Z', '+00:00')
                )
                if timestamp.tzinfo is None:
                    timestamp = timestamp.replace(tzinfo=timezone.utc)

                age = now - timestamp.astimezone(timezone.utc)
                if timedelta(0) <= age <= scared_window:
                    security_alerts.append(alert)
            except (ValueError, TypeError):
                continue

        if security_alerts:
            return 'Scared','I noticed a security event. Let us check it carefully.'
        if pred.get('risk'): return 'Worried','The recent trend suggests a possible problem ahead.'
        try:
            if float(r.get('disk_free_gb','999')) < float(os.getenv('DISK_FREE_WARNING_GB','5')): return 'Hungry','My disk space is running low.'
            if r.get('temp_c','NA') not in ('NA','') and float(r['temp_c']) > float(os.getenv('TEMP_WARNING_C','80')): return 'Feverish','Things are getting a little hot.'
            if r.get('temp_c','NA') in ('NA','') and float(r.get('swap_pct','0')) > float(os.getenv('SWAP_WARNING','50')): return 'Feverish','Swap usage is unusually high for this machine.'
            cpu_high = float(r.get('cpu_pct', '0')) > float(os.getenv('CPU_WARNING', '70'))
            load_high = float(r.get('load1', '0')) > float(os.getenv('LOAD_WARNING', '2.0'))
            if cpu_high or load_high: return 'Tired','The CPU or system load is high. I need a short break.'

            # Sleeping requires a sustained low-activity window, not one quiet sample.
            window=max(1, int(180 / max(1, int(os.getenv('COLLECT_INTERVAL','5')))))
            recent=(rows or [])[-window:]
            if len(recent) >= window and all(float(x.get('cpu_pct','100')) < float(os.getenv('LOW_ACTIVITY_CPU','5')) and float(x.get('load1','100')) < .2 for x in recent): return 'Sleeping','The system has been quiet for several minutes. I am taking a nap.'
        except (ValueError, TypeError): pass
        return 'Happy','All systems look calm. I feel great!'

if __name__ == '__main__':
    ThreadingHTTPServer(('0.0.0.0',8080), Handler).serve_forever()
