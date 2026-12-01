import contextlib
import io
import unittest
from unittest.mock import patch
from uuid import uuid4
from seed_demo import MEMBERS, fixtures, pdf, seed, interactive


class FakeApi:
    def __init__(self):
        self.tables = {t: [] for t in ['profiles', 'categories', 'campaigns', 'campaign_beneficiaries', 'campaign_documents']}
        self.users = []
        self.resets = 0

    def rows(self, table, query):
        rows = self.tables.get(table, [])
        for part in query.split('&'):
            if '=eq.' in part:
                key, value = part.split('=eq.', 1)
                rows = [r for r in rows if str(r.get(key)) == value]
        return rows

    def call(self, path, method='GET', data=None, **kwargs):
        if path.startswith('/storage/') or '/rpc/' in path:
            return []
        if path.startswith('/auth/v1/admin/users'):
            if method == 'GET': return {'users': self.users}
            if method == 'PUT': self.resets += 1; return {}
            user = {'id': str(uuid4()), 'email': data['email'], 'email_confirmed_at': 'confirmed'}
            self.users.append(user)
            self.tables['profiles'].append({'id': user['id'], 'full_name': data['user_metadata']['full_name']})
            return user
        table = path.split('/rest/v1/')[1].split('?')[0]
        if method == 'POST':
            row = {'id': str(uuid4()), **data}; self.tables[table].append(row); return [row]
        if method == 'PATCH':
            for row in self.rows(table, path.split('?')[1]): row.update(data)
            return []
        raise AssertionError(path)


class SeedTests(unittest.TestCase):
    def test_preview_returns_to_menu(self):
        answers = iter(['1', '', '0'])
        output = io.StringIO()
        with patch.dict('os.environ', {}, clear=True), contextlib.redirect_stdout(output):
            interactive(lambda _: next(answers))
        self.assertIn('AKUN ANGGOTA', output.getvalue())
        self.assertEqual(output.getvalue().count('1. Lihat akun'), 2)

    def test_connection_error_keeps_menu_open(self):
        answers = iter(['3', '', '0'])
        output = io.StringIO()
        with patch.dict('os.environ', {'ITSBISA_SECRET_KEY': 'test-key'}, clear=True), patch('seed_demo.Api') as api, contextlib.redirect_stdout(output):
            api.return_value.call.side_effect = RuntimeError('HTTP 401: Key tidak valid')
            interactive(lambda _: next(answers))
        self.assertIn('GAGAL:', output.getvalue())
        self.assertNotIn('test-key', output.getvalue())
        self.assertEqual(output.getvalue().count('1. Lihat akun'), 2)

    def test_menu_setup_and_cancel_does_not_seed(self):
        answers = iter(['2', '', '', '5', 'BATAL', '', '0'])
        secrets = iter(['test-secret', 'test-password'])
        with patch.dict('os.environ', {}, clear=True), patch('seed_demo.seed') as run, contextlib.redirect_stdout(io.StringIO()):
            interactive(lambda _: next(answers), lambda _: next(secrets))
        run.assert_not_called()

    def test_fixtures(self):
        data = fixtures()
        self.assertEqual(len({x['id'] for x in data}), 14)
        self.assertEqual(len({x['nrp'] for x in data}), len(MEMBERS))
        self.assertEqual(len({x['category'] for x in data}), 5)
        self.assertEqual(sum(x['status'] == 'active' for x in data), 12)
        self.assertTrue(pdf().startswith(b'%PDF-1.4'))

    def test_repeat_keeps_users_campaigns_and_passwords(self):
        api = FakeApi()
        with contextlib.redirect_stdout(io.StringIO()):
            seed(api, 'test-only-password')
            seed(api, 'test-only-password')
        self.assertEqual(len(api.users), 7)
        self.assertEqual(len(api.tables['campaigns']), 14)
        self.assertEqual(len(api.tables['campaign_documents']), 14)
        self.assertEqual(len(api.tables['campaign_beneficiaries']), 14)
        self.assertEqual(api.resets, 0)
        with contextlib.redirect_stdout(io.StringIO()): seed(api, 'test-only-password', True)
        self.assertEqual(api.resets, 7)


if __name__ == '__main__': unittest.main()
