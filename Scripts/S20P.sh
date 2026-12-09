#!/bin/bash
# S20P / Padavanonly 6.6 compatibility. Run from the OpenWrt source root.
set -euo pipefail
[[ "$WRT_CONFIG" == S20P-* && "$WRT_SOURCE" == padavanonly/immortalwrt-mt798x-6.6 ]] || exit 0

case "$1" in
prepare)
    # Correct only redundant Kconfig self-edges and the duplicate mutual
    # exclusion for the two Mihomo variants. Keep package runtime conflicts.
    python3 - <<'PY'
from pathlib import Path
p = Path("scripts/package-metadata.pl")
s = p.read_text()
anchor = '\t\tmy $m = $dep->{$depend};\n\t\t$res .= "\\t\\t$m $depend\\n";'
fixed = r'''
		my $m = $dep->{$depend};
		# A package selecting itself is a no-op; a pure positive OR
		# dependency containing itself is tautological when selected.
		my $self = "PACKAGE_$pkgname";
		next if $m eq 'select' && $depend =~ /^\Q$self\E(?:\s+if\s+.*)?$/;
		if ($m eq 'depends on') {
			my $expr = $depend;
			$expr =~ s/^\((.*)\)$/$1/;
			my @terms = split /\s*\|\|\s*/, $expr;
			next if @terms && !grep(!/^PACKAGE_[\w+.-]+$/, @terms) && grep($_ eq $self, @terms);
		}
		$res .= "\t\t$m $depend\n";'''.strip('\n')
assert s.count(anchor) == 1, "Unexpected package-metadata dependency generator"
s = s.replace(anchor, fixed)
anchor = '\t\tnext unless $package{$depend};\n\t\t$res .= "\\t\\tdepends on m || (PACKAGE_$depend != y)\\n";'
fixed = r'''
		next unless $package{$depend};
		# Keep alpha -> meta exclusion, but not its duplicate reverse
		# edge: Kconfig treats the two negative edges as a cycle.
		next if $pkgname eq 'mihomo-meta' && $depend eq 'mihomo-alpha'
			&& grep { $_ eq 'mihomo-meta' } @{$package{$depend}->{conflicts} || []};
		$res .= "\t\tdepends on m || (PACKAGE_$depend != y)\n";'''.strip('\n')
assert s.count(anchor) == 1, "Unexpected package-metadata conflict generator"
p.write_text(s.replace(anchor, fixed))
PY
    perl -c scripts/package-metadata.pl
    # OpenSSH package defaults to disabling password authentication.
    # Put our existing policy first in its installed main config, without
    # enabling empty passwords.
    python3 - <<'PY'
from pathlib import Path
p = Path("feeds/packages/net/openssh/Makefile")
s = p.read_text()
anchor = "\tsed -i 's,#PasswordAuthentication yes,PasswordAuthentication no,g' $(1)/etc/ssh/sshd_config"
assert s.count(anchor) == 1, "OpenSSH install recipe changed"
s = s.replace(anchor, anchor + "\n\tsed -i -e '1iPermitRootLogin yes' -e '1iPasswordAuthentication yes' $(1)/etc/ssh/sshd_config")
p.write_text(s)
PY
    ;;
settings)
    if [[ "$WRT_CONFIG" == S20P-WIFI-YES ]]; then
        # This upstream uses the UCI-generating ucode template, not a
        # legacy set-wireless.sh script. Set all three fields together.
        python3 - <<'PY'
import os, re
from pathlib import Path
p = Path("package/network/config/wifi-scripts/files/lib/wifi/mac80211.uc")
s = p.read_text()
for field, value in (("ssid", os.environ["WRT_SSID"]), ("encryption", "psk2"), ("key", os.environ["WRT_WORD"])):
    if not re.fullmatch(r"[A-Za-z0-9_.-]+", value):
        raise SystemExit("Unsupported character in Wi-Fi default: " + field)
    pattern = r"(?m)^set \S+\." + field + r"='.*'$"
    s, n = re.subn(pattern, lambda m: m.group(0).split("=", 1)[0] + "='" + value + "'", s)
    if n != 1:
        raise SystemExit("Unexpected Wi-Fi template: " + field)
p.write_text(s)
PY
    fi
    ;;
validate)
    # Check the actual defconfig, not the input fragments. Do not silently
    # claim a requested package was installed when Kconfig dropped it.
    python3 - <<'PY'
import os, re
from pathlib import Path
cfg = dict(re.findall(r"^(CONFIG_[\w+.-]+)=(.*)$", Path(".config").read_text(), re.M))
root = Path(os.environ["GITHUB_WORKSPACE"])
requested = {}
private = {}
for name in ("GENERAL.txt", "PRIVATE.txt"):
    for key, value in re.findall(r"^(CONFIG_[\w+.-]+)=(.*)$", (root / "Config" / name).read_text(), re.M):
        requested[key] = value
        if name == "PRIVATE.txt":
            private[key] = value
for key, value in re.findall(r"^(CONFIG_[\w+.-]+)=(.*)$", os.environ.get("WRT_PACKAGE", "").replace(r"\n", "\n"), re.M):
    requested[key] = value
required = [
    "CONFIG_TARGET_DEVICE_mediatek_filogic_DEVICE_supergateway_s20p",
    "CONFIG_PACKAGE_kmod-mediatek_hnat",
    "CONFIG_PACKAGE_kmod-ipt-nat",
    "CONFIG_PACKAGE_luci",
    "CONFIG_PACKAGE_luci-theme-aurora",
]
errors = [k + " expected=y actual=" + cfg.get(k, "unset") for k in required if cfg.get(k) != "y"]
for k in ("CONFIG_PACKAGE_cpufreq", "CONFIG_PACKAGE_luci-app-cpufreq"):
    if cfg.get(k) in ("y", "m"):
        errors.append(k + " unexpectedly enabled")
missing = [k for k, v in requested.items() if k.startswith("CONFIG_PACKAGE_") and v == "y" and cfg.get(k) != "y"]
for k in missing:
    print("::warning::Requested package not built in: " + k + " (" + cfg.get(k, "unset") + ")")
    # Do not spend hours compiling a firmware already known to be missing
    # the user's explicitly selected LuCI apps or primary service packages.
    if k in private and (k.startswith("CONFIG_PACKAGE_luci-app-") or k in {
        "CONFIG_PACKAGE_luci-proto-wireguard", "CONFIG_PACKAGE_node",
        "CONFIG_PACKAGE_node-npm", "CONFIG_PACKAGE_openssh-server",
        "CONFIG_PACKAGE_smartdns", "CONFIG_PACKAGE_vsftpd",
        "CONFIG_PACKAGE_ua3f", "CONFIG_PACKAGE_ttyd", "CONFIG_PACKAGE_wireguard-tools"
    }):
        errors.append("Requested user application missing: " + k)
if requested.get("CONFIG_NODEJS_22") == "y" and cfg.get("CONFIG_NODEJS_22") != "y":
    errors.append("Node.js 22 selection missing")
for k in errors:
    print("::error::" + k)
print("S20P configuration check: %d requested packages not built in, %d critical errors" % (len(missing), len(errors)))
if errors:
    raise SystemExit(1)
PY
    ;;
manifest)
    python3 - <<'PY'
import os, re
from pathlib import Path
target = Path("bin/targets/mediatek/filogic")
images = list(target.glob("*supergateway_s20p*sysupgrade.bin"))
if not images:
    raise SystemExit("S20P sysupgrade image missing")
manifests = list(target.glob("*supergateway_s20p*.manifest"))
if not manifests:
    raise SystemExit("S20P device manifest missing")
for manifest in manifests:
    packages = set(re.findall(r"^(\S+)\s+-\s+", manifest.read_text(), re.M))
    if not packages:
        raise SystemExit("Unrecognized package manifest: " + str(manifest))
    required = {"kmod-mediatek_hnat"}
    forbidden = {"cpufreq", "luci-app-cpufreq"}
    if os.environ["WRT_CONFIG"] == "S20P-WIFI-YES":
        required.add("kmod-mt7915e")
    else:
        forbidden.update({"kmod-mt7915e", "kmod-mt_wifi", "kmod-mt7986-firmware",
                          "mt7986-wo-firmware", "wpad-openssl"})
    missing = sorted(required - packages)
    unexpected = sorted(forbidden & packages)
    if missing or unexpected:
        raise SystemExit("S20P manifest mismatch: missing=%s unexpected=%s" % (missing, unexpected))
    print("S20P image and package manifest verified: " + manifest.name)
PY
    ;;
*)
    echo "Usage: $0 prepare|settings|validate|manifest" >&2
    exit 2
    ;;
esac
