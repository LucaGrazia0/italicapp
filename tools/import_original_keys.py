"""Archive the published textual FRIDA keys; never substitute a generated key.

One isolated cookie session per key is essential: view_external6 uses session
state. Keep the original HTML in cache, and only ship validated text/links.
"""
import argparse
from collections import defaultdict
from datetime import datetime, timezone
import hashlib
from html.parser import HTMLParser
import json
from pathlib import Path
import re
import time
import unicodedata
from urllib.parse import parse_qs, urlparse, urljoin
from urllib.request import build_opener, HTTPCookieProcessor, Request
from http.cookiejar import CookieJar

ROOT = Path(__file__).resolve().parents[1]
BASE = 'https://italic.units.it/flora/index.php?'
POLICY = 'https://italic.units.it/?c=62&procedure=base&t=61'


class Element:
    def __init__(self, tag='', attrs=()):
        self.tag, self.attrs, self.children = tag, dict(attrs), []

    def text(self):
        return ''.join(c if isinstance(c, str) else c.text() for c in self.children)

    def walk(self, tag):
        for c in self.children:
            if isinstance(c, Element):
                if tag is None or c.tag == tag:
                    yield c
                yield from c.walk(tag)


class Document(HTMLParser):
    def __init__(self, text):
        super().__init__(convert_charrefs=True)
        self.root = Element()
        self.stack = [self.root]
        self.feed(text)

    def handle_starttag(self, tag, attrs):
        node = Element(tag, attrs)
        self.stack[-1].children.append(node)
        if tag == 'br':
            node.children.append('\n')
        if tag not in {'area', 'base', 'br', 'col', 'embed', 'hr', 'img',
                       'input', 'link', 'meta', 'param', 'source', 'wbr'}:
            self.stack.append(node)

    def handle_endtag(self, tag):
        for i in range(len(self.stack) - 1, 0, -1):
            if self.stack[i].tag == tag:
                del self.stack[i:]
                break

    def handle_data(self, data):
        self.stack[-1].children.append(data)


def clean(value):
    return ' '.join(value.replace('\xa0', ' ').split())


def parse_catalogue(text):
    """Read the two published sections, stopping before the genus index."""
    section, entries, seen = None, [], set()
    short = {51: 'Carso classico', 241: 'Italia settentrionale',
             1611: 'Alpi · fascia alpina', 9707: 'Lituania'}
    for node in Document(text).root.walk(None):
        if node.tag == 'b':
            heading = clean(node.text())
            if heading == 'Local floras (complete)':
                section = 'local'
            elif heading == 'Keys to the lichens of Italy':
                section = 'italy'
            elif heading.startswith('Genera for which'):
                section = None
        if node.tag != 'a' or section is None:
            continue
        url = urlparse(node.attrs.get('href', ''))
        params = parse_qs(url.query)
        if (url.scheme not in {'http', 'https'} or url.netloc != 'italic.units.it'
                or url.path != '/flora/index.php'
                or params.get('procedure') != ['ext_key_home']):
            continue
        key_id = int(params['key_id'][0])
        if key_id <= 0 or (section, key_id) in seen:
            raise ValueError('Invalid or duplicate catalogue key')
        seen.add((section, key_id))
        title = clean(node.text())
        entries.append({'id': key_id, 'category': section,
                        'shortTitle': short.get(key_id, title), 'name': title,
                        'url': f'{BASE}procedure=ext_key_home&key_id={key_id}'})
    if not any(e['category'] == 'local' for e in entries) or not any(e['category'] == 'italy' for e in entries):
        raise ValueError('Published catalogue sections not found')
    return {'schemaVersion': 1, 'sourceUrl': 'https://italic.units.it/?procedure=idkeys',
            'accessedOn': datetime.now(timezone.utc).date().isoformat(),
            'sourceSha256': hashlib.sha256(text.encode('utf-8')).hexdigest(),
            'keys': entries}


def normalized(value):
    return clean(unicodedata.normalize('NFKC', value)).casefold()


def taxon_index(reference):
    index = defaultdict(set)
    for t in reference:
        for name in [t['scientificName'], *t.get('synonyms', [])]:
            index[normalized(name)].add(t['italicId'])
    return index


def parse_key(text, index):
    doc = Document(text).root
    grouped = defaultdict(list)
    rows = list(doc.walk('tr'))
    for n, row in enumerate(rows):
        cells = [c for c in row.children if isinstance(c, Element) and c.tag == 'td']
        if len(cells) == 2 and cells[1].attrs.get('colspan') == '2':
            # ext_key_text renders a terminal lead, taxon and description as
            # separate consecutive rows, unlike view_external6's three cells.
            number, label = [clean(c.text()) for c in cells]
            if not number.isdigit() or not label or n + 1 >= len(rows):
                continue
            terminal = [c for c in rows[n + 1].children
                        if isinstance(c, Element) and c.tag == 'td']
            if (len(terminal) != 2 or clean(terminal[0].text()) or
                    terminal[1].attrs.get('align') != 'right'):
                raise ValueError('Terminal lead has no adjacent source taxon')
            result = clean(terminal[1].text())
        elif len(cells) == 3:
            number, label, result = [clean(c.text()) for c in cells]
        else:
            continue
        if not number.isdigit() or not label or not result:
            continue
        choice = {'label': label}
        if result.isdigit():
            choice['target'] = int(result)
        else:
            choice['name'] = result
            matches = index.get(normalized(result), set())
            if len(matches) == 1:
                choice['italicId'] = next(iter(matches))
            if n + 1 < len(rows):
                detail = rows[n + 1]
                detail_cells = [c for c in detail.children if isinstance(c, Element) and c.tag == 'td']
                if len(detail_cells) == 1 and detail_cells[0].attrs.get('colspan') == '3':
                    choice['description'] = clean(detail_cells[0].text())
            if len(cells) == 2 and n + 2 < len(rows):
                detail_cells = [c for c in rows[n + 2].children
                                if isinstance(c, Element) and c.tag == 'td']
                if (len(detail_cells) == 2 and not clean(detail_cells[0].text())
                        and detail_cells[1].attrs.get('colspan') == '2'):
                    choice['description'] = clean(detail_cells[1].text())
        grouped[int(number)].append(choice)
    if 1 not in grouped:
        raise ValueError('No first couplet in the published textual key')
    if any(len(choices) != 2 for choices in grouped.values()):
        raise ValueError('The published text does not contain two leads per couplet')
    # Allow shared continuations, but reject cycles and disconnected material.
    active, visited, missing = set(), set(), set()

    def visit(number):
        if number in active:
            raise ValueError('Cycle in the published key')
        if number in visited:
            return
        if number not in grouped:
            missing.add(number)
            return
        active.add(number)
        for c in grouped[number]:
            if 'target' in c:
                visit(c['target'])
        active.remove(number)
        visited.add(number)

    visit(1)
    disconnected = sorted(set(grouped) - visited)
    for number in disconnected:
        visit(number)  # Also reject cycles in disconnected source material.
    return ([{'number': n, 'choices': cs} for n, cs in sorted(grouped.items())],
            sorted(missing), disconnected)


def metadata(home, key_id):
    doc = Document(home).root
    # The visible title is a bold element, followed by authors and apparatus.
    title = next((clean(b.text()) for b in doc.walk('b') if clean(b.text())), '')
    if not title:
        title = next((clean(t.text()) for t in doc.walk('title') if clean(t.text())), '')
    if not title:
        raise ValueError('Key title unavailable')
    intro = next((c for c in doc.walk('div') if c.attrs.get('align') == 'justify'), None)
    introduction = clean(intro.text()) if intro else ''
    # Text preceding the introduction contains the visible author credits.
    prefix = home.split('<div align="justify">')[0]
    credit_doc = Document(prefix).root
    centers = list(credit_doc.walk('center'))
    credits = ''
    for c in reversed(centers):
        value = clean(c.text())
        if title in value:
            credits = clean(value.split(title, 1)[1])
            break
    return {'title': title, 'credits': credits, 'introduction': introduction,
            'sourceUrl': f'{BASE}procedure=ext_key_home&key_id={key_id}',
            'license': 'CC BY-SA 4.0', 'licenseSource': POLICY}


def fetch(key_id, directory, refresh=False, multi_form=False):
    home_path, text_path = directory / f'{key_id}-home.html', directory / f'{key_id}-text.html'
    if not refresh and home_path.exists() and text_path.exists():
        return home_path.read_bytes(), text_path.read_bytes()
    op = build_opener(HTTPCookieProcessor(CookieJar()))
    op.addheaders = [('User-Agent', 'ItalicGo offline key archiver (https://github.com/LucaGrazia0/italicapp)')]
    home = op.open(f'{BASE}procedure=ext_key_home&key_id={key_id}', timeout=35).read()
    # Follow the public IDENTIFY form and its full-text link in one session.
    forms = [f for f in Document(home.decode('utf-8')).root.walk('form')
             if 'IDENTIFY' in f.text()]
    if not forms:
        raise ValueError('No public identify action on this key home page')
    action = urljoin(BASE, forms[0].attrs.get('action', ''))
    if urlparse(action).netloc != 'italic.units.it':
        raise ValueError('Unexpected identify host')
    if multi_form:
        action = f'{BASE}procedure=ext_key_multi&key_id={key_id}'
        start = op.open(action, timeout=60).read()
    else:
        start = op.open(Request(action, data=b'uno='), timeout=60).read()
    links = [a for a in Document(start.decode('utf-8')).root.walk('a')
             if clean(a.text()) == 'Textual key to all taxa']
    if not links:
        raise ValueError('No public full textual key link')
    target = urljoin(BASE, links[0].attrs.get('href', ''))
    if urlparse(target).netloc != 'italic.units.it':
        raise ValueError('Unexpected full-text host')
    text = op.open(target, timeout=240).read()
    home_path.write_bytes(home)
    text_path.write_bytes(text)
    (directory / f'{key_id}-retrieval.json').write_text(json.dumps({
        'identifyUrl': action, 'fullTextUrl': target}, indent=2) + '\n')
    return home, text


def build(catalogue, reference, directory, selected=None, refresh=False, multi_form_ids=()):
    index, keys = taxon_index(reference), []
    ids = sorted(set(selected) if selected else {
        int(parse_qs(urlparse(e['url']).query)['key_id'][0]) for e in catalogue['keys']})
    for position, key_id in enumerate(ids, 1):
        failure = None
        for attempt in range(2):
            try:
                home, raw = fetch(key_id, directory, refresh=refresh, multi_form=key_id in multi_form_ids)
                details = metadata(home.decode('utf-8'), key_id)
                if metadata(raw.decode('utf-8'), key_id)['title'] != details['title']:
                    raise ValueError('Textual key does not match the requested home page')
                nodes, missing, disconnected = parse_key(raw.decode('utf-8'), index)
                item = {'id': key_id, 'status': 'available',
                        **details,
                        'accessedOn': datetime.fromtimestamp((directory / f'{key_id}-text.html').stat().st_mtime, timezone.utc).date().isoformat(),
                        'sha256': hashlib.sha256(raw).hexdigest(),
                        'homeSha256': hashlib.sha256(home).hexdigest(),
                        'nodes': nodes, 'missingTargets': missing,
                        'unreachableCouplets': disconnected}
                retrieval = directory / f'{key_id}-retrieval.json'
                if retrieval.exists():
                    item['retrieval'] = json.loads(retrieval.read_text())
                keys.append(item)
                print(f'{position}/{len(ids)} {key_id}: {len(nodes)} couplets', flush=True)
                failure = None
                break
            except Exception as error:
                failure = f'{type(error).__name__}: {error}'
                if attempt == 0:
                    time.sleep(1)
        if failure:
            keys.append({'id': key_id, 'status': 'unavailable', 'reason': failure})
            print(f'{position}/{len(ids)} {key_id}: unavailable: {failure}', flush=True)
        time.sleep(.15)
    return {'schemaVersion': 1,
            'source': 'Published ITALIC/FRIDA original textual keys',
            'accessedOn': datetime.now(timezone.utc).date().isoformat(),
            'scope': 'Texts and numbered routes; original online illustrations are not bundled here.',
            'keys': keys}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--ids', type=int, nargs='+')
    parser.add_argument('--index-html', type=Path, help='Refresh the catalogue from saved official index HTML')
    parser.add_argument('--refresh', action='store_true')
    parser.add_argument('--multi-form-ids', type=int, nargs='+', default=[],
                        help='Use the alternate public multi-access entry for these keys')
    parser.add_argument('--merge', action='store_true', help='Preserve existing archived keys')
    parser.add_argument('--output', type=Path, default=ROOT / 'assets/italic/original_keys_v1.json')
    args = parser.parse_args()
    directory = ROOT / 'cache/italic_original_keys'
    directory.mkdir(parents=True, exist_ok=True)
    if args.index_html:
        catalog = parse_catalogue(args.index_html.read_text())
        (ROOT / 'assets/italic/original_key_catalog_v1.json').write_text(
            json.dumps(catalog, ensure_ascii=False, indent=2) + '\n')
    catalogue = json.loads((ROOT / 'assets/italic/italic_genus_keys.json').read_text())
    published = ROOT / 'assets/italic/original_key_catalog_v1.json'
    if published.exists():
        catalogue['keys'] += json.loads(published.read_text())['keys']
    reference = json.loads((ROOT / 'assets/italic/italic_checklist.json').read_text())['taxa']
    result = build(catalogue, reference, directory, args.ids, args.refresh, args.multi_form_ids)
    if args.merge and args.output.exists():
        previous = json.loads(args.output.read_text())
        merged = {k['id']: k for k in previous['keys']}
        for item in result['keys']:
            if item['status'] != 'available' and merged.get(item['id'], {}).get('status') == 'available':
                raise ValueError('Refusing to replace an available key with a failed acquisition')
            merged[item['id']] = item
        result['keys'] = [merged[i] for i in sorted(merged)]
    args.output.write_text(json.dumps(result, ensure_ascii=False, separators=(',', ':')) + '\n')
    print(json.dumps({'keys': len(result['keys']),
                      'available': sum(k['status'] == 'available' for k in result['keys']),
                      'bytes': args.output.stat().st_size}), flush=True)


if __name__ == '__main__':
    main()
