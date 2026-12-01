"""Exercise a relocated portable release on a clean Windows/macOS CI host."""
import argparse
import hashlib
import http.client
import json
import os
from pathlib import Path
import platform
import re
import signal
import subprocess
import tempfile
import time
import zipfile


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('archive', type=Path)
    parser.add_argument('--output', type=Path, required=True)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    machine = 'Windows' if os.name == 'nt' else 'Mac'
    root = Path(tempfile.mkdtemp(prefix='Italic Go prova è &! '))
    records = None
    with zipfile.ZipFile(args.archive) as z:
        for entry in z.infolist():
            target = root / entry.filename
            if entry.filename.startswith('/') or '..' in Path(entry.filename).parts:
                raise ValueError('Unsafe package path')
            target.parent.mkdir(parents=True, exist_ok=True)
            target.write_bytes(z.read(entry))
            if os.name != 'nt':
                target.chmod((entry.external_attr >> 16) & 0o777)
        folder = root / z.namelist()[0].split('/')[0]
        records = json.loads((folder / 'CONTENUTO.json').read_text(encoding='utf-8'))
        for item in records['files']:
            assert hashlib.sha256((folder / item['path']).read_bytes()).hexdigest() == item['sha256'], item['path']
    launcher = folder / ('Apri Italic Go.cmd' if machine == 'Windows' else 'Apri Italic Go.command')
    env = os.environ.copy()
    # Deliberately break host language settings; the included -I runtime must ignore them.
    env.update(PYTHONHOME=str(root / 'missing-host-python'), PYTHONPATH=str(root / 'missing-packages'))
    env['PATH'] = str(root / 'no-development-tools')
    def command(option):
        if os.name == 'nt':
            return f'"{os.environ["COMSPEC"]}" /d /s /c ""{launcher}" {option}"'
        return [str(launcher), option]
    result = subprocess.run(command('--verify'), env=env, capture_output=True, timeout=90)
    (args.output / 'launcher-verification.log').write_bytes(result.stdout + result.stderr)
    assert result.returncode == 0, (result.stdout + result.stderr).decode(errors='replace')
    log = (args.output / 'server.log').open('wb')
    server = subprocess.Popen(command('--no-browser'), env=env, stdout=log, stderr=subprocess.STDOUT,
                              start_new_session=os.name != 'nt')
    report = {'platform': machine, 'host': platform.platform(), 'architecture': platform.machine(),
              'version': records['version'], 'build': records['build'],
              'relocationPath': str(folder), 'archiveSha256': hashlib.sha256(args.archive.read_bytes()).hexdigest(),
              'allPackageFileHashesVerified': len(records['files']), 'noHostPythonOrFlutterOnPATH': True,
              'gatekeeperApprovalTested': False, 'files': records['files']}
    try:
        for _ in range(90):
            try:
                c = http.client.HTTPConnection('127.0.0.1', 8782, timeout=2)
                c.request('GET', '/__italic_go_desktop_status__')
                response = c.getresponse(); status = json.loads(response.read()); c.close()
                assert Path(status['directory']).resolve() == (folder / 'web').resolve()
                break
            except (OSError, ValueError):
                if server.poll() is not None:
                    raise RuntimeError((args.output / 'server.log').read_text(errors='replace'))
                time.sleep(1)
        else:
            raise RuntimeError('Portable server did not start')
        from playwright.sync_api import sync_playwright
        errors, blocked, failed_local = [], [], []
        with sync_playwright() as p:
            browser = p.chromium.launch(headless=True)
            context = browser.new_context(viewport={'width': 1280, 'height': 850}, service_workers='block')
            def local_only(route):
                if route.request.url.startswith(('http://127.0.0.1:8782/', 'blob:', 'data:')):
                    route.continue_()
                else:
                    blocked.append(route.request.url)
                    route.abort()
            context.route('**/*', local_only)
            page = context.new_page()
            page.on('pageerror', lambda e: errors.append(str(e)))
            page.on('response', lambda r: failed_local.append(r.url) if r.status >= 400 and r.url.startswith('http://127.0.0.1') else None)
            page.set_default_timeout(45000)
            report.update(pageErrors=errors, blockedExternalRequests=blocked, failedLocalRequests=failed_local)
            try:
                page.goto('http://127.0.0.1:8782/', wait_until='networkidle')
                page.get_by_role('button', name='Enable accessibility').dispatch_event('click')
                (args.output / 'startup-dom.html').write_text(page.content(),encoding='utf-8')
                page.get_by_text('Nessuna osservazione', exact=False).wait_for(timeout=45000)
                page.screenshot(path=str(args.output / 'diary.png'))
                page.get_by_role('button', name='Impostazioni', exact=True).click()
                page.get_by_role('button', name='Dati e archiviazione', exact=True).click()
                page.get_by_role('button', name=re.compile('Strumenti e dati')).click()
                page.get_by_role('button', name=re.compile('Chiavi originali ITALIC')).click()
                page.get_by_role('textbox', name='Cerca un genere').click()
                page.get_by_role('textbox', name='Cerca un genere').press_sequentially('Peltigera')
                page.get_by_text('1 voce del catalogo', exact=True).wait_for(timeout=15000)
                page.screenshot(path=str(args.output / 'search-peltigera.png'))
                page.get_by_role('button', name=re.compile('Peltigera')).click()
                page.get_by_role('button', name=re.compile('A.*Alternativa A.*cyanobacterial', re.S)).click()
                page.get_by_role('button', name=re.compile('A.*Alternativa A.*Thallus with soredia, isidia or schizidia', re.S)).wait_for()
                page.get_by_role('button', name=re.compile('20 taxa rimasti')).wait_for()
                page.screenshot(path=str(args.output / 'peltigera-step-2.png'))
                # Use only synthetic data in the isolated browser profile, never a user's diary.
                page.evaluate('''() => new Promise((resolve,reject) => {
                  const request = indexedDB.open('italicapp_observations');
                  request.onerror=()=>reject(String(request.error));
                  request.onsuccess=()=>{ const db=request.result;
                    const tx=db.transaction('observations','readwrite');
                    tx.objectStore('observations').put({id:'portability-check',
                      createdAt:'2026-12-01T10:00:00.000Z',rank:'undetermined',notes:'Prova portabilità'});
                    tx.oncomplete=()=>{db.close();resolve(true)}; tx.onerror=()=>reject(String(tx.error));
                  };
                })''')
                page.reload(wait_until='networkidle')
                page.get_by_role('button', name='Enable accessibility').wait_for(state='attached',timeout=45000)
                page.get_by_role('button', name='Enable accessibility').dispatch_event('click')
                (args.output / 'reload-dom.html').write_text(page.content(),encoding='utf-8')
                page.get_by_role('button', name=re.compile('Scegli specie')).wait_for(timeout=45000)
                saved = page.evaluate('''() => new Promise((resolve,reject) => {
                  const request=indexedDB.open('italicapp_observations');
                  request.onsuccess=()=>{const db=request.result;const tx=db.transaction('observations');
                    const row=tx.objectStore('observations').get('portability-check');
                    row.onsuccess=()=>{db.close();resolve(row.result.notes)};row.onerror=()=>reject('read failed')};
                })''')
                assert saved == 'Prova portabilità'
                page.screenshot(path=str(args.output / 'diary-after-reload.png'))
                # One known public species photo is also served locally.
                catalogue = json.loads((folder / 'web/assets/assets/italic/species_photos_v1.json').read_text(encoding='utf-8'))
                photo = catalogue['photos'][0]
                c=http.client.HTTPConnection('127.0.0.1',8782,timeout=10)
                c.request('GET','/assets/'+photo['asset']);response=c.getresponse();data=response.read();c.close()
                assert response.status == 200 and hashlib.sha256(data).hexdigest()==photo['sha256']
                report.update(browser='Chromium clean profile', offlineFirstLoad=True,
                              originalPeltigeraNavigation=True, localPhotoVerified=True, diarySurvivesReload=True,
                              pageErrors=errors, blockedExternalRequests=blocked, failedLocalRequests=failed_local)
                assert not errors, errors
                assert not failed_local, failed_local
            except BaseException:
                page.screenshot(path=str(args.output / 'failure.png'))
                (args.output / 'failure-dom.html').write_text(page.content(),encoding='utf-8')
                raise
            browser.close()
        report['result'] = 'passed'
    finally:
        if os.name == 'nt':
            taskkill = Path(os.environ['SystemRoot']) / 'System32/taskkill.exe'
            subprocess.run([str(taskkill), '/PID', str(server.pid), '/T', '/F'], capture_output=True)
        else:
            os.killpg(server.pid, signal.SIGTERM)
        log.close()
        (args.output / 'portability.json').write_text(json.dumps(report,indent=2),encoding='utf-8')
    print(json.dumps({k:v for k,v in report.items() if k != 'files'},indent=2),flush=True)


if __name__ == '__main__':
    main()
