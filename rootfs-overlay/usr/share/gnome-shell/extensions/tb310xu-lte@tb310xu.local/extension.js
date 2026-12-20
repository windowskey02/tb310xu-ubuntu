// SPDX-License-Identifier: GPL-2.0-or-later
//
// Quick settings toggle for the TB310XU LTE data connection.
// Calls the passwordless /usr/local/sbin/tb310xu-lte helper.

import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import GObject from 'gi://GObject';

import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as QuickSettings from 'resource:///org/gnome/shell/ui/quickSettings.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

const LTE_BIN = '/usr/local/sbin/tb310xu-lte';

function runLte(args, callback) {
    try {
        const proc = Gio.Subprocess.new(
            ['sudo', '-n', LTE_BIN, ...args],
            Gio.SubprocessFlags.STDOUT_PIPE | Gio.SubprocessFlags.STDERR_SILENCE);
        proc.communicate_utf8_async(null, null, (p, res) => {
            try {
                const [, out] = p.communicate_utf8_finish(res);
                callback(out ? out.trim() : '');
            } catch (e) {
                callback(null);
            }
        });
    } catch (e) {
        callback(null);
    }
}

const LteToggle = GObject.registerClass(
class LteToggle extends QuickSettings.QuickMenuToggle {
    _init() {
        super._init({
            title: 'Mobile Data',
            iconName: 'network-cellular-4g-symbolic',
            toggleMode: true,
            menuEnabled: false,
        });

        this._timerId = 0;
        this._refresh();
        this._timerId = GLib.timeout_add_seconds(GLib.PRIORITY_DEFAULT, 10, () => {
            this._refresh();
            return GLib.SOURCE_CONTINUE;
        });
        this.connect('clicked', () => this._onClicked());
    }

    _refresh() {
        runLte(['status'], out => {
            if (out === null)
                return;
            const on = out === 'on' || out.startsWith('on ');
            const ip = on ? out.split(/\s+/)[1] : '';
            this.checked = on;
            this.subtitle = on ? (ip || 'Connected') : 'Off';
        });
    }

    _onClicked() {
        const wantOn = this.checked;
        runLte([wantOn ? 'up' : 'down'], () => this._refresh());
    }

    destroy() {
        if (this._timerId) {
            GLib.source_remove(this._timerId);
            this._timerId = 0;
        }
        super.destroy();
    }
});

export default class Tb310xuLteExtension extends Extension {
    enable() {
        this._toggle = new LteToggle();
        Main.panel.statusArea.quickSettings.menu.addItem(this._toggle);
    }

    disable() {
        this._toggle?.destroy();
        this._toggle = null;
    }
}
