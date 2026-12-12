#!/bin/sh
set -eu

linux_dir=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
dts_patch="$linux_dir/files/0002-dts-Add-oppo-device-trees.patch"
recipe="$linux_dir/linux-beluga_p.bb"
kernel_tree=${1:-${KERNEL_TREE:-}}

fail()
{
    echo "retained-frame safety: $*" >&2
    exit 1
}

require()
{
    needle=$1
    file=$2
    grep -Fq "$needle" "$file" ||
        fail "missing '$needle' in $file"
}

reject()
{
    pattern=$1
    file=$2
    ! grep -Eq "$pattern" "$file" ||
        fail "unexpected retention property '$pattern' in $file"
}

[ -r "$dts_patch" ] || fail "missing Beluga DT patch"
[ -r "$recipe" ] || fail "missing Beluga kernel recipe"

require 'android-msm-beluga-4.9-pie-wear-mr2' "$recipe"
require 'SRCREV = "c9e8c2ecb9a8b9453504c12469b73a3947060a4e"' "$recipe"
require 'qcom,dsi-pref-prim-pan = <&dsi_everdisplay_320x360_cmd>;' "$dts_patch"
require 'dsi_everdisplay_320x360_cmd: qcom,mdss_dsi_everdisplay_320x360_cmd {' "$dts_patch"
require 'dsi_visionox_402x476_cmd: qcom,mdss_dsi_visionox_402x476_cmd {' "$dts_patch"
require '&mdss_dsi0 {' "$dts_patch"
[ "$(grep -Fc 'qcom,mdss-dsi-panel-type = "dsi_cmd_mode";' "$dts_patch")" -eq 2 ] ||
    fail "expected two RM69090 command-panel definitions"
[ "$(grep -Fc 'qcom,mdss-dsi-virtual-channel-id = <0>;' "$dts_patch")" -eq 2 ] ||
    fail "expected virtual channel 0 on both candidate panels"
[ "$(grep -Fc 'qcom,mdss-dsi-stream = <0>;' "$dts_patch")" -eq 2 ] ||
    fail "expected stream 0 on both candidate panels"
require 'qcom,mdss-dsi-lane-map = "lane_map_0123";' "$dts_patch"
require '05 01 00 00 50 00 01 11' "$dts_patch"
require '05 01 00 00 00 00 01 28' "$dts_patch"
require '05 01 00 00 60 00 01 10' "$dts_patch"
require '15 01 00 00 00 00 02 4f 01' "$dts_patch"
reject '^\+[[:space:]]*qcom,suspend-ulps-enabled' "$dts_patch"
reject '^\+[[:space:]]*qcom,partial-update-enabled' "$dts_patch"
reject '^\+.*(PSR|psr|panel[-_]self[-_]refresh)' "$dts_patch"

if [ -z "$kernel_tree" ]; then
    echo "retained-frame safety: DT recipe checks PASS (KERNEL_TREE not supplied)"
    exit 0
fi

panel="$kernel_tree/drivers/video/fbdev/msm/mdss_dsi_panel.c"
dsi="$kernel_tree/drivers/video/fbdev/msm/mdss_dsi.c"
fb="$kernel_tree/drivers/video/fbdev/msm/mdss_fb.c"
mdp="$kernel_tree/drivers/video/fbdev/msm/mdss_mdp.c"

[ -r "$panel" ] || fail "missing patched MDSS DSI panel source"
[ -r "$dsi" ] || fail "missing patched MDSS DSI source"
[ -r "$fb" ] || fail "missing patched MDSS fbdev source"
[ -r "$mdp" ] || fail "missing patched MDSS MDP source"

require 'mdss_dsi_panel_cmds_send(ctrl, &ctrl->off_cmds, CMD_REQ_COMMIT);' "$panel"
require '#ifdef CONFIG_OPPO' "$panel"
require 'msleep(80);' "$panel"
require 'ret = msm_mdss_enable_vreg(' "$dsi"
require 'ctrl_pdata->panel_power_data.num_vreg, 0);' "$dsi"
require 'ret = mdss_dsi_panel_reset(pdata, 0);' "$dsi"
require 'mdss_fb_release_fences(mfd);' "$fb"
require 'case FB_BLANK_POWERDOWN:' "$fb"
require 'mdss_mdp_memory_retention_ctrl(' "$mdp"
require 'MEM_RETAIN_OFF,' "$mdp"
require 'PERIPH_RETAIN_OFF);' "$mdp"

echo "retained-frame safety: pinned source checks PASS"
