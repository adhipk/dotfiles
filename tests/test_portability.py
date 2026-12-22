"""Render the personal profile without running hooks or contacting remotes."""
import json
import os
from pathlib import Path
import subprocess
import tempfile
import tomllib
import unittest

ROOT = Path(__file__).resolve().parents[1]
PRIVATE = 'raycast-lucide-excalidraw'


class PortabilityTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory(prefix="Mac user's setup ")
        self.addCleanup(temp.cleanup)
        self.home = Path(temp.name).resolve()
        self.root = self.home / 'alternate checkout'
        self.root.mkdir()
        for name in ['home', 'modules', '.chezmoiroot']:
            (self.root / name).symlink_to(ROOT / name)
        self.env = dict(os.environ, HOME=str(self.home), DOTFILES_DIR=str(ROOT))
        for key in ('DOTFILES_PRIVATE_PROJECTS', 'DOTFILES_MANAGER_ROOT'):
            self.env.pop(key, None)

    def render(self, source):
        return subprocess.check_output(
            ['chezmoi', '-S', self.root, '-D', self.home, 'execute-template'],
            input=(ROOT / source).read_text(), text=True, env=self.env)

    def check_projects(self, private):
        externals = tomllib.loads(self.render('home/.chezmoiexternal.toml.tmpl'))
        self.assertEqual(any(PRIVATE in path for path in externals), private)
        public = [entry['url'] for path, entry in externals.items() if path.startswith('projects/')]
        self.assertEqual(len(public), 5)
        self.assertTrue(all(url.startswith('https://github.com/') for url in public))
        hook = self.render('home/.chezmoiscripts/run_after_sync-external-projects.sh.tmpl')
        self.assertEqual(PRIVATE in hook, private)
        subprocess.run(['bash', '-n'], input=hook, text=True, check=True)
        pins = self.render('modules/dependencies/install/apply-git-pins.sh.tmpl')
        self.assertEqual('Including private checkout' in pins, private)
        report = subprocess.check_output(
            [ROOT / 'modules/dependencies/bin/dotfiles-deps', 'status', '--json'],
            text=True, env=self.env)
        self.assertEqual(PRIVATE in report, private)
        self.assertNotIn('homebrew:cask:qutebrowser', report)

    def test_neovim_lock_ships_with_source(self):
        lock = 'nvim/nvim-pack-lock.json'
        self.assertTrue((ROOT / lock).is_file())
        if (ROOT / '.git').exists():
            files = subprocess.check_output(
                ['git', 'ls-files', '--cached', '--others', '--exclude-standard', '--', lock],
                cwd=ROOT, text=True)
            self.assertEqual(files.strip(), lock)

    def test_private_projects(self):
        self.check_projects(False)
        self.env['DOTFILES_PRIVATE_PROJECTS'] = '1'
        self.check_projects(True)
        del self.env['DOTFILES_PRIVATE_PROJECTS']
        (self.home / '.local/share/raycast-extensions' / PRIVATE / '.git').mkdir(parents=True)
        self.check_projects(True)

    def test_alternate_checkout(self):
        manager = self.home / 'dotfiles-manager'
        manager.write_text(self.render('home/bin/executable_dotfiles-manager.tmpl'))
        for root in [self.root, self.home / 'override']:
            if root != self.root:
                self.env['DOTFILES_MANAGER_ROOT'] = str(root)
            output = subprocess.check_output(['bash', manager, 'debug'],
                                             text=True, env=self.env)
            self.assertIn(f'root={root}\n', output)
        ui = self.render('home/bin/executable_dotfiles-manager-ui.tmpl')
        compile(ui, 'dotfiles-manager-ui', 'exec')
        self.assertIn(json.dumps(str(self.root)), ui)
        for bridge, shell in [('home/bin/executable_reset-yabai.tmpl', 'zsh'),
                              ('home/dot_config/skhd/executable_show_keys.sh.tmpl', 'bash')]:
            script = self.render(bridge)
            subprocess.run([shell, '-n'], input=script, text=True, check=True)
            self.assertIn('alternate checkout', script)

    def test_pager_fallback(self):
        shell = self.render('home/dot_zshrc.tmpl')
        # Stop before sourcing machine-local files and Antigen plugins.
        prefix = shell.split('# Keep secrets', 1)[0]
        probe = 'command() { return 1; }\n' + prefix + '\nprint -r -- "$MANPAGER"'
        result = subprocess.check_output(['zsh', '-f'], input=probe, text=True,
                                         env=dict(self.env, MANPAGER='less'))
        self.assertEqual(result.strip(), 'less')


if __name__ == '__main__':
    unittest.main()
