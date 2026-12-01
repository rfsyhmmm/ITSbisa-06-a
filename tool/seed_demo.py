"""Supabase demo seeder. Uses stdlib only; never embed admin keys in Flutter."""
import argparse
import json
import os
import getpass
from urllib.parse import urlparse
from datetime import datetime, timedelta, timezone
from urllib.request import Request, urlopen
from urllib.error import HTTPError
from uuid import uuid5, NAMESPACE_URL

MEMBERS = [
    ('5026241009', 'Adiiba Putri Hanifah'),
    ('5026241086', 'Rafsyah Fachri Isfansyah'),
    ('5026241102', 'Laurentius Lafrellio Soewandi'),
    ('5026241116', 'Ailsa Des Daneela'),
    ('5026241124', 'Muhammad Trinanda Thoriq'),
    ('5026241174', 'Muhammad Faqih Maulana'),
    ('5026241199', 'Satya Azka Aqilla'),
]
CATEGORIES = [('ukt', 'UKT'), ('biaya-hidup', 'Biaya Hidup'),
              ('kesehatan', 'Kesehatan'), ('bencana-musibah', 'Bencana/Musibah'),
              ('kegiatan-mahasiswa', 'Kegiatan Mahasiswa')]
TITLES = ['Dukungan UKT Semester Depan', 'Paket Makan Mahasiswa',
          'Dukungan Pemeriksaan Kesehatan', 'Pemulihan Perlengkapan Pasca Banjir',
          'Kegiatan Relawan Mahasiswa', 'Bantuan UKT Mahasiswa Perantau',
          'Dukungan Biaya Kos', 'Paket Kesehatan Mahasiswa',
          'Bantuan Kebutuhan Darurat', 'Kegiatan Belajar Bersama',
          'Dukungan UKT Akhir Semester', 'Paket Kebutuhan Harian',
          'Dukungan Perawatan Mahasiswa', 'Pemulihan Kebutuhan Belajar']


def fixtures():
    return [dict(index=i, nrp=MEMBERS[i % 7][0], category=i % 5,
                 title='[DEMO] ' + title,
                 id=str(uuid5(NAMESPACE_URL, 'itsbisa-demo-v1/' + str(i))),
                 status='active' if i < 12 else ('pending_review' if i == 12 else 'draft'),
                 days=[3, 7, 14, 21, 30, 45, 5][i % 7],
                 target=[1500000, 750000, 2000000, 3000000, 1000000][i % 5])
            for i, title in enumerate(TITLES)]


class Api:
    def __init__(self, url, key):
        self.url = url.rstrip('/')
        self.headers = {'apikey': key, 'Authorization': 'Bearer ' + key}

    def call(self, path, method='GET', data=None, raw=None, mime=None):
        headers = dict(self.headers)
        if raw is None and data is not None:
            raw = json.dumps(data).encode()
            headers['Content-Type'] = 'application/json'
        if mime:
            headers['Content-Type'] = mime
            headers['x-upsert'] = 'true'
        if path.startswith('/rest/'):
            headers['Prefer'] = 'return=representation'
        req = Request(self.url + path, data=raw, headers=headers, method=method)
        try:
            with urlopen(req, timeout=30) as response:
                body = response.read()
                return json.loads(body) if body else None
        except HTTPError as error:
            # Do not expose server response bodies, keys or user credentials.
            hint = {401: 'Key tidak valid atau tidak memiliki akses pengelola.',
                    403: 'Akses ditolak. Gunakan secret/service_role key proyek yang benar.',
                    404: 'Endpoint/objek belum tersedia. Periksa URL proyek dan migrasi 003.'}.get(error.code, 'Periksa konfigurasi proyek dan struktur database.')
            raise RuntimeError(f'HTTP {error.code}: {method} {path.split("?")[0]}. {hint}') from None

    def rows(self, table, query):
        return self.call('/rest/v1/' + table + '?' + query)


def pdf():
    """A small valid PDF explicitly identifying itself as a simulated document."""
    content = b'BT /F1 16 Tf 50 740 Td (ITSbisa DEMO - simulated supporting document) Tj ET'
    objects = [b'<< /Type /Catalog /Pages 2 0 R >>',
               b'<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
               b'<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] /Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
               b'<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
               b'<< /Length ' + str(len(content)).encode() + b' >>\nstream\n' + content + b'\nendstream']
    result = b'%PDF-1.4\n'; offsets = [0]
    for i, obj in enumerate(objects, 1):
        offsets.append(len(result))
        result += f'{i} 0 obj\n'.encode() + obj + b'\nendobj\n'
    start = len(result)
    result += b'xref\n0 6\n0000000000 65535 f \n'
    result += b''.join(f'{x:010d} 00000 n \n'.encode() for x in offsets[1:])
    return result + f'trailer\n<< /Size 6 /Root 1 0 R >>\nstartxref\n{start}\n%%EOF\n'.encode()


def seed(api, password, reset_passwords=False):
    print('\n[1/4] Memeriksa migrasi dan bucket dokumen...', flush=True)
    # Preflight before creating users: migration and required storage must exist.
    api.rows('donations', 'select=request_id&limit=0')
    api.rows('payment_transactions', 'select=redirect_url,checkout_started_at,needs_review&limit=0')
    api.call('/storage/v1/bucket/campaign-documents')
    api.call('/rest/v1/rpc/get_money_campaigns', 'POST', {'p_limit': 1})
    users = {}; page = 1
    while True:
        batch = api.call(f'/auth/v1/admin/users?page={page}&per_page=1000').get('users', [])
        users.update({u['email'].lower(): u for u in batch if u.get('email')})
        if len(batch) < 1000: break
        page += 1
    print('[2/4] Menyiapkan tujuh akun anggota...', flush=True)
    ids = {}
    for nrp, name in MEMBERS:
        email = nrp + '@student.its.ac.id'; user = users.get(email)
        if user is None:
            user = api.call('/auth/v1/admin/users', 'POST', {
                'email': email, 'password': password, 'email_confirm': True,
                'user_metadata': {'full_name': name, 'itsbisa_demo': True}})
            print(f'Created demo user: {email}')
        elif reset_passwords:
            api.call('/auth/v1/admin/users/' + user['id'], 'PUT',
                     {'password': password, 'email_confirm': True})
            print(f'Updated requested demo password: {email}')
        elif not user.get('email_confirmed_at'):
            raise RuntimeError(f'{email}: existing email unconfirmed; use --reset-passwords for the requested test setup')
        else:
            print(f'Akun sudah ada; password dipertahankan: {email}', flush=True)
        ids[nrp] = user['id']
        profiles = api.rows('profiles', 'select=id,full_name&id=eq.' + user['id'])
        if not profiles:
            raise RuntimeError('Profile trigger missing; repair create_profile before retrying')
        if not profiles[0].get('full_name'):
            api.call('/rest/v1/profiles?id=eq.' + user['id'], 'PATCH', {'full_name': name})
        # Do not change roles or overwrite existing payout/profile data.
    print('[3/4] Menyiapkan kategori...', flush=True)
    cats = []
    existing = api.rows('categories', 'select=id,name,slug,is_active')
    for slug, name in CATEGORIES:
        found = next((c for c in existing if c['slug'] == slug or c['name'].casefold() == name.casefold()), None)
        if found and not found['is_active']:
            raise RuntimeError(f'Category {name} is inactive; review it before seeding')
        if not found:
            found = api.call('/rest/v1/categories', 'POST', {'name': name, 'slug': slug, 'is_active': True})[0]
        cats.append(found['id'])
    print('[4/4] Menyiapkan 14 kampanye dan dokumen simulasi...', flush=True)
    for f in fixtures():
        cid = f['id']; owner = ids[f['nrp']]
        prior = api.rows('campaigns', 'select=id,owner_id,title,status&id=eq.' + cid)
        if prior:
            if prior[0]['owner_id'] != owner or prior[0]['title'] != f['title']:
                raise RuntimeError('Seed ID collision; existing campaign was not modified')
            if prior[0]['status'] != 'draft':
                print('Kept existing campaign: ' + f['title']); continue
        else:
            api.call('/rest/v1/campaigns', 'POST', {
                'id': cid, 'owner_id': owner, 'category_id': cats[f['category']],
                'title': f['title'], 'campaign_type': 'money', 'status': 'draft',
                'story': 'DATA DEMO untuk pengujian aplikasi ITSbisa. Bukan penggalangan dana nyata. '
                         + f['title'] + '. Digunakan untuk menguji pencarian, kategori, detail, dan alur donasi Sandbox.',
                'target_amount': f['target'], 'collected_amount': 0, 'is_urgent': f['days'] <= 7,
                'deadline': (datetime.now(timezone.utc) + timedelta(days=f['days'])).isoformat()})
        if not api.rows('campaign_beneficiaries', 'select=id&campaign_id=eq.' + cid):
            api.call('/rest/v1/campaign_beneficiaries', 'POST', {
                'campaign_id': cid, 'recipient_type': 'Mahasiswa (simulasi)',
                'recipient_name': 'Penerima DEMO ' + str(f['index'] + 1), 'is_self': True})
        path = owner + '/' + cid + '/seed-demo.pdf'
        if not api.rows('campaign_documents', 'select=id&campaign_id=eq.' + cid + '&file_path=eq.' + path):
            # Upsert supports retry after an upload whose response was lost.
            api.call('/storage/v1/object/campaign-documents/' + path, 'POST', raw=pdf(), mime='application/pdf')
            api.call('/rest/v1/campaign_documents', 'POST', {
                'campaign_id': cid, 'document_type': 'pendukung',
                'file_path': path, 'file_name': 'seed-demo.pdf'})
        api.call('/rest/v1/campaigns?id=eq.' + cid + '&status=eq.draft', 'PATCH', {'status': f['status']})
        print('Seeded ' + f['status'] + ': ' + f['title'])


def preview():
    print('\nAKUN ANGGOTA')
    for nrp, name in MEMBERS:
        print(f'  {nrp}@student.its.ac.id - {name}')
    print('\nKAMPANYE: 14 total, 12 aktif, 1 menunggu verifikasi, 1 draf.')
    for f in fixtures():
        print(f"  {f['nrp']} | {f['title']} | {f['status']}")
    print('Preview ini belum mengubah data Supabase.')


def interactive(input_fn=input, secret_fn=getpass.getpass):
    config = {
        'url': os.environ.get('SUPABASE_URL', 'https://qiapjprevekcaedrvqfk.supabase.co').rstrip('/'),
        'key': os.environ.get('ITSBISA_SECRET_KEY', ''),
        'password': os.environ.get('ITSBISA_SEED_PASSWORD', ''),
    }
    print('ITSbisa - Seeder akun anggota dan kampanye DEMO')
    print('Key/password hanya disimpan dalam memori selama program terbuka.')
    while True:
        try:
            print(f"\nProyek: {config['url']}")
            print('Key pengelola: ' + ('sudah diisi' if config['key'] else 'BELUM DIISI'))
            print('Password anggota: ' + ('sudah diisi' if config['password'] else 'BELUM DIISI'))
            print('\n  1. Lihat akun dan kampanye yang akan dibuat'
                  '\n  2. Isi/ubah koneksi dan password anggota'
                  '\n  3. Tes akses pengelola ke Supabase (baca saja)'
                  '\n  4. Buat akun + kampanye (password akun lama dipertahankan)'
                  '\n  5. Buat akun + kampanye dan samakan password ketujuh akun'
                  '\n  0. Keluar')
            choice = input_fn('\nPilih menu [0-5]: ').strip()
            if choice == '0':
                print('Program ditutup.'); return
            if choice == '1':
                preview()
            elif choice == '2':
                url = input_fn('URL Supabase (Enter untuk memakai URL di atas): ').strip() or config['url']
                parsed = urlparse(url)
                if parsed.scheme != 'https' or not parsed.hostname or parsed.path not in ('', '/') or parsed.query or parsed.fragment or parsed.username:
                    raise ValueError('Isi URL proyek berbentuk https://nama-proyek.supabase.co')
                config['url'] = url.rstrip('/')
                print('Ambil secret/service_role key dari Dashboard Supabase > Settings/API Keys.')
                print('Input key dan password disembunyikan; Enter mempertahankan nilai lama.')
                key = secret_fn('Secret/service_role key: ').strip()
                if key: config['key'] = key
                password = secret_fn('Password untuk akun anggota: ')
                if password:
                    if len(password) < 8: raise ValueError('Password minimal 8 karakter.')
                    config['password'] = password
                print('Konfigurasi diperbarui.')
            elif choice in ('3', '4', '5'):
                if not config['key']: raise ValueError('Isi key pengelola melalui menu 2 terlebih dahulu.')
                api = Api(config['url'], config['key'])
                if choice == '3':
                    print('Memeriksa akses Admin API...', flush=True)
                    api.call('/auth/v1/admin/users?page=1&per_page=1')
                    api.rows('campaigns', 'select=id&limit=0')
                    print('BERHASIL: akses pengelola dan tabel kampanye tersedia.')
                else:
                    if len(config['password']) < 8: raise ValueError('Isi password anggota melalui menu 2 terlebih dahulu.')
                    print(f"Tujuan: {config['url']}\n7 akun anggota dan 14 kampanye DEMO.")
                    if choice == '5':
                        print('Password ketujuh akun lama juga diganti dan emailnya dikonfirmasi untuk pengujian.')
                    print('Role akun, transaksi, dan saldo kampanye yang sudah ada tidak ditimpa.')
                    if input_fn('Ketik JALANKAN untuk menerapkan: ').strip() == 'JALANKAN':
                        seed(api, config['password'], choice == '5')
                        print('\nSELESAI. Refresh Home/Donasi di aplikasi atau cek Dashboard Supabase.')
                    else:
                        print('Dibatalkan; tidak ada proses seed yang dijalankan.')
            else:
                print('Pilihan tidak dikenal. Masukkan angka 0 sampai 5.')
            input_fn('\nTekan Enter untuk kembali ke menu...')
        except (EOFError, KeyboardInterrupt):
            print('\nProgram ditutup. Jika seed sedang berjalan, sebagian data mungkin sudah dibuat; jalankan ulang untuk melanjutkan.')
            return
        except Exception as error:
            # Only print messages sanitized by Api or authored validation; never raw HTTP payloads.
            if isinstance(error, (RuntimeError, ValueError)):
                print('\nGAGAL: ' + str(error))
            else:
                print('\nGAGAL: Tidak dapat menghubungi layanan. Periksa koneksi internet/URL lalu coba lagi.')
            print('Program tetap terbuka. Perbaiki konfigurasi di menu 2 atau tes koneksi di menu 3.')
            try: input_fn('Tekan Enter untuk kembali ke menu...')
            except (EOFError, KeyboardInterrupt): return


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--apply', action='store_true', help='Write to the configured test project')
    parser.add_argument('--reset-passwords', action='store_true', help='Reset existing seven member accounts and confirm their emails')
    parser.add_argument('--preview', action='store_true', help='Print preview and exit without opening the menu')
    args = parser.parse_args()
    if not args.apply:
        if args.preview: preview()
        else: interactive()
        return
    url = os.environ.get('SUPABASE_URL', '')
    key = os.environ.get('ITSBISA_SECRET_KEY', '')
    password = os.environ.get('ITSBISA_SEED_PASSWORD', '')
    if not url.startswith('https://') or not key or len(password) < 8:
        parser.error('Set SUPABASE_URL, ITSBISA_SECRET_KEY and ITSBISA_SEED_PASSWORD (min 8 characters) in the process environment')
    seed(Api(url, key), password, args.reset_passwords)
    print('Seeding completed. Existing non-draft campaigns, roles, balances and transactions were not overwritten.')


if __name__ == '__main__':
    main()
