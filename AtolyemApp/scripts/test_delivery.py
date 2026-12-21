import os
import tempfile
import subprocess
import sys
import unittest
from pathlib import Path
from unittest.mock import patch
import release
import ship


class DeliveryTests(unittest.TestCase):
    def test_resume_rejects_older_test_for_different_tree(self):
        with tempfile.TemporaryDirectory() as tmp:
            pending = Path(tmp) / 'delivery-pending'
            stamp = Path(tmp) / 'tests-green'
            stamp.write_text('other')
            os.utime(stamp, (1, 1))
            pending.write_text('expected')
            with patch.object(ship, 'marker', return_value=pending), patch.object(ship, 'run'), \
                 patch.object(release, 'clean'), patch('verify.stamp_text', return_value='other'), \
                 patch.object(release, 'install', side_effect=SystemExit) as install:
                with self.assertRaises(SystemExit):
                    ship.finish(ship.REPO, retested=True)
                install.assert_called_once_with('expected', ship.restart)
                self.assertTrue(pending.exists())

    def test_direct_install_fails(self):
        p = subprocess.run([sys.executable, release.__file__], capture_output=True, text=True)
        self.assertNotEqual(p.returncode, 0)
        self.assertIn('Doğrudan kurulum kapalı', p.stderr)

    def test_modified_checkout_stops_before_merge(self):
        with patch.object(ship, 'repos', return_value=('feature/A-1', [ship.REPO])), \
             patch.object(ship, 'md_only', return_value=False), \
             patch.object(ship, 'main_checkout', return_value=ship.REPO), \
             patch.object(release, 'git', side_effect=['feature/A-1', ' M a.swift']), \
             patch.object(ship, 'run') as run:
            with self.assertRaises(SystemExit):
                ship.merge()
            run.assert_not_called()

    def test_wrong_branch_untracked_and_modified_files(self):
        for branch, status in [('feature/A-1', ''), ('main', '?? new.swift'), ('main', ' M file')]:
            with patch.object(release, 'git', side_effect=[branch, status]), self.assertRaises(SystemExit):
                release.clean(Path('repo'), 'main')

    def test_only_clean_merged_tested_pair_can_release(self):
        for remote, tested, ok in [('other', 'pair', False), ('head', 'old', False), ('head', 'pair', True)]:
            with patch.object(release, 'git', side_effect=['main', '', 'head', remote] * 2), \
                 patch.object(release, 'stamp_text', return_value='pair'):
                if ok:
                    release.validate(tested)
                else:
                    with self.assertRaises(SystemExit):
                        release.validate(tested)

    def test_release_requires_team_signature(self):
        for info, ok in [('TeamIdentifier=not set', False), ('Signature=adhoc', False), ('TeamIdentifier=ABCDE12345', True)]:
            result = subprocess.CompletedProcess([], 0, '', info)
            with patch.object(release.subprocess, 'run', return_value=result):
                if ok:
                    release.require_team(Path('Atolyem.app'))
                else:
                    with self.assertRaises(SystemExit):
                        release.require_team(Path('Atolyem.app'))

    def test_kit_change_needs_tagged_pin(self):
        for pinned, ok in [('old', False), ('head', True)]:
            with patch.object(ship, 'pinned_kit', return_value=pinned), patch.object(ship, 'run', return_value='head'):
                if ok:
                    ship.require_kit_pin()
                else:
                    with self.assertRaises(SystemExit):
                        ship.require_kit_pin()

    def test_pr_without_base_pushes_and_opens_pr_once(self):
        for open_prs, last in [('[]', 'create'), ('[{"number": 1}]', 'view')]:
            with patch.object(ship, 'PR_SHIP', Path('/yok/pr_ship.py')), \
                 patch.object(ship, 'branch', return_value='feature/A-1'), \
                 patch.object(ship, 'run', side_effect=['', open_prs, 'url']) as run:
                self.assertEqual(ship.deliver(ship.REPO), 'url')
                self.assertEqual(run.call_args_list[0].args[0][:2], ['git', 'push'])
                self.assertEqual(run.call_args_list[-1].args[0][:3], ['gh', 'pr', last])

    def test_merge_without_base_uses_gh(self):
        with patch.object(ship, 'PR_SHIP', Path('/yok/pr_ship.py')), \
             patch.object(ship, 'branch', return_value='feature/A-1'), \
             patch.object(ship, 'run', return_value='merged') as run:
            ship.deliver(ship.REPO, merge=True)
            run.assert_called_once_with(['gh', 'pr', 'merge', 'feature/A-1', '--merge'], ship.REPO)

    def test_stamp_without_kit_covers_app_only(self):
        import verify
        with patch.object(verify, 'HAS_KIT', False), patch.object(verify, 'tree_hash', return_value='h') as tree:
            self.assertEqual(verify.stamp_text(), 'app h\nkit yok\n')
            tree.assert_called_once_with(verify.REPO)


if __name__ == '__main__':
    unittest.main()
