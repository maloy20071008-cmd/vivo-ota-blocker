#!/system/bin/sh

VIVO_MODULE_ID=block_vivo_ota
VIVO_BACKEND_PREFERENCE_FILE=.config-backend
# 覆盖 Funtouch / OriginOS 各代机型的固件版本属性（优先使用增量/完整格式版本）。
VIVO_VERSION_PROPS='ro.vivo.product.version.incremental ro.vivo.product.version ro.vivo.system.product.version ro.build.version.bbk ro.vivo.carton.version ro.vivo.default.version ro.vivo.dyn.product.version ro.vivo.dyn.software.version ro.vivo.build.version.incremental ro.vivo.build.version ro.build.version.incremental'
# 除主属性外，只对设备实际存在的同源固件版本属性做同格式伪装。
VIVO_EXTRA_OTA_PROPS='ro.vivo.product.version ro.vivo.system.product.version ro.build.version.bbk ro.vivo.carton.version ro.vivo.default.version ro.vivo.dyn.product.version ro.vivo.dyn.software.version ro.vivo.build.version.incremental ro.vivo.build.version'

sanitize_single_line() {
  printf '%s' "$1" | tr '\r\n' '  ' | tr -s ' ' | sed 's/^ *//;s/ *$//'
}

# 仅用 POSIX shell 参数展开校验主版本号之后的部分：
# 至少一个 .数字 段，末尾可再跟一个 .任意内容 段（如 .W30.V000L1）。
# 避免依赖 Android toybox sed 不支持的 \+ / \{0,1\}。
_vivo_valid_ota_tail() {
  _vivo_tail=$1
  case "$_vivo_tail" in
    .[0-9]*) _vivo_tail=${_vivo_tail#.} ;;
    *) return 1 ;;
  esac
  while :; do
    _vivo_digits=${_vivo_tail%%[!0-9]*}
    [ -n "$_vivo_digits" ] || return 1
    _vivo_tail=${_vivo_tail#"$_vivo_digits"}
    [ -n "$_vivo_tail" ] || return 0
    case "$_vivo_tail" in
      .*) _vivo_tail=${_vivo_tail#.} ;;
      -*) return 0 ;;
      *) return 1 ;;
    esac
    case "$_vivo_tail" in
      '') return 1 ;;
      [0-9]*) continue ;;
      .*) return 1 ;;
      *) return 0 ;;
    esac
  done
}

# 自动屏蔽未来更新：保留 OriginOS / Funtouch 主版本号和可选前缀，把后续版本段全部抬到 999。
# 例：16.1.19.0.W30.V000L1 / 16.1.20.1.W30.V000L1 -> 16.999.999.999
# 带前缀：PD2054B_A_1.20.10 -> PD2054B_A_1.999.999.999
# 解析结果保存在 _vivo_ota_prefix / _vivo_ota_major。
_vivo_parse_ota_version() {
  _vivo_parse_input=$(sanitize_single_line "$1")
  _vivo_ota_prefix=
  _vivo_ota_major=
  [ -n "$_vivo_parse_input" ] || return 1
  case "$_vivo_parse_input" in
    [0-9]*)
      _transform_major=${_vivo_parse_input%%[!0-9]*}
      if [ -n "$_transform_major" ]; then
        _transform_tail=${_vivo_parse_input#"$_transform_major"}
        if _vivo_valid_ota_tail "$_transform_tail"; then
          _vivo_ota_major=$_transform_major
          return 0
        fi
      fi
      ;;
  esac

  # 兜底：带字母前缀的版本号（PD2301B_A_16.3.13.0... / PD2054B_A_1.20.10），保留前缀。
  _transform_prefix=
  _transform_rest=$_vivo_parse_input
  _transform_best_prefix=
  _transform_best_major=
  while [ -n "$_transform_rest" ]; do
    _transform_char=${_transform_rest%"${_transform_rest#?}"}
    _transform_rest=${_transform_rest#?}
    _transform_prefix=$_transform_prefix$_transform_char
    case "$_transform_char" in
      [0-9.]) continue ;;
    esac
    _transform_major=${_transform_rest%%[!0-9]*}
    [ -n "$_transform_major" ] || continue
    _transform_tail=${_transform_rest#"$_transform_major"}
    if _vivo_valid_ota_tail "$_transform_tail"; then
      _transform_best_prefix=$_transform_prefix
      _transform_best_major=$_transform_major
    fi
  done
  [ -n "$_transform_best_major" ] || return 1
  _vivo_ota_prefix=$_transform_best_prefix
  _vivo_ota_major=$_transform_best_major
  return 0
}

transform_ota_version() {
  _vivo_parse_ota_version "$1" || return 1
  printf '%s%s.999.999.999' "$_vivo_ota_prefix" "$_vivo_ota_major"
}

transform_ota_version_numeric() {
  _vivo_parse_ota_version "$1" || return 1
  printf '%s.999.999.999' "$_vivo_ota_major"
}

is_trusted_real_version() {
  version=$(sanitize_single_line "$1")
  [ -n "$version" ] || return 1
  transformed=$(transform_ota_version "$version") || return 1
  [ "$version" != "$transformed" ] || return 1
  # 旧版 X.Y.Z.999 与新版 X.999.999.999 伪装值都不能被当作真实版本保存
  case "$version" in
    *.999) return 1 ;;
  esac
  return 0
}

preserve_real_version() {
  version=$(sanitize_single_line "$1")
  [ -n "$version" ] || return 1
  temp_file=$MODDIR/.real-version.tmp.$$
  printf '%s\n' "$version" > "$temp_file" || return 1
  mv "$temp_file" "$MODDIR/real-version"
}

read_reported_ota_version() {
  for prop in $VIVO_VERSION_PROPS; do
    value=$(getprop "$prop" 2>/dev/null) || value=
    value=$(sanitize_single_line "$value")
    [ -n "$value" ] || continue
    if is_trusted_real_version "$value"; then
      printf '%s' "$value"
      return 0
    fi
  done
  return 1
}

get_real_version() {
  if [ -f "$MODDIR/real-version" ]; then
    version=$(sed -n '1p' "$MODDIR/real-version")
    version=$(sanitize_single_line "$version")
    [ -n "$version" ] && {
      printf '%s' "$version"
      return
    }
  fi
  if version=$(read_reported_ota_version); then
    printf '%s' "$version"
    return
  fi
  _vivo_get_first_prop $VIVO_VERSION_PROPS
}

_vivo_installed_module_dir() {
  printf '%s' "${VIVO_INSTALLED_MODULE_DIR:-/data/adb/modules/$VIVO_MODULE_ID}"
}

_vivo_read_trusted_real_version() {
  _vivo_real_version_file=$1
  [ -f "$_vivo_real_version_file" ] || return 1
  _vivo_real_version=$(sed -n '1p' "$_vivo_real_version_file")
  _vivo_real_version=$(sanitize_single_line "$_vivo_real_version")
  is_trusted_real_version "$_vivo_real_version" || return 1
  printf '%s' "$_vivo_real_version"
}

_vivo_read_trusted_module_prop_version() {
  _vivo_module_prop_file=$1
  [ -f "$_vivo_module_prop_file" ] || return 1

  _vivo_module_description=$(sed -n 's/^description=//p' "$_vivo_module_prop_file" | sed -n '1p')
  _vivo_module_version=$(printf '%s\n' "$_vivo_module_description" | sed -n 's/^.*系统版本: \([^|]*\).*$/\1/p')
  _vivo_module_version=$(sanitize_single_line "$_vivo_module_version")
  is_trusted_real_version "$_vivo_module_version" || return 1
  printf '%s' "$_vivo_module_version"
}

resolve_install_real_version() {
  _vivo_reported_version=$(sanitize_single_line "${1:-}")

  _vivo_saved_version=$(_vivo_read_trusted_real_version "$MODDIR/real-version") && {
    printf '%s' "$_vivo_saved_version"
    return
  }

  _vivo_prior_module_dir=$(_vivo_installed_module_dir)
  if [ "$_vivo_prior_module_dir" != "$MODDIR" ]; then
    _vivo_saved_version=$(_vivo_read_trusted_real_version "$_vivo_prior_module_dir/real-version") && {
      printf '%s' "$_vivo_saved_version"
      return
    }
    _vivo_saved_version=$(_vivo_read_trusted_module_prop_version "$_vivo_prior_module_dir/module.prop") && {
      printf '%s' "$_vivo_saved_version"
      return
    }
  fi

  if is_trusted_real_version "$_vivo_reported_version"; then
    printf '%s' "$_vivo_reported_version"
    return
  fi
  # 当前属性可能已被旧版伪装成 .999，或设备只有旧版属性（如 ro.vivo.product.version）。
  _vivo_reported_version=$(read_reported_ota_version) || return 1
  printf '%s' "$_vivo_reported_version"
}

detect_device_status() {
  passed=$(getprop ro.vendor.seed.customize.passed 2>/dev/null)
  if [ -n "$passed" ]; then
    [ "$passed" = yes ] && { printf normal; return; }
    printf abnormal
    return
  fi

  oem=$(getprop ro.vivo.oem.name 2>/dev/null)
  seed=$(getprop ro.vendor.seed.customize 2>/dev/null)
  rpmb=$(getprop ro.vendor.rpmb.customize 2>/dev/null)
  if [ -n "$oem" ] && [ -n "$seed" ] && [ -n "$rpmb" ]; then
    [ "$oem" = "$seed" ] && [ "$seed" = "$rpmb" ] && { printf normal; return; }
    printf abnormal
    return
  fi
  printf unknown
}

detect_space_status() {
  verifiedbootstate=$(getprop ro.boot.verifiedbootstate 2>/dev/null)
  veritymode=$(getprop ro.boot.veritymode 2>/dev/null)
  if [ -n "$verifiedbootstate" ] && [ -n "$veritymode" ]; then
    [ "$verifiedbootstate" = green ] && [ "$veritymode" = enforcing ] && {
      printf normal
      return
    }
    printf abnormal
    return
  fi
  printf unknown
}

_vivo_config_key_valid() {
  case "$1" in
    ota_enabled|space_enabled|device_enabled|device_ui_locked|integrity_enabled|e2ee_enabled|gpsu_enabled) return 0 ;;
    *) return 1 ;;
  esac
}

_vivo_run_ksud() {
  if command -v ksud >/dev/null 2>&1; then
    KSU_MODULE=$VIVO_MODULE_ID command ksud "$@"
  elif [ -x /data/adb/ksud ]; then
    KSU_MODULE=$VIVO_MODULE_ID /data/adb/ksud "$@"
  else
    return 127
  fi
}

_vivo_ksu_config_get() {
  _vivo_run_ksud module config get "$1" 2>/dev/null
}

_vivo_ksu_config_set() {
  _vivo_run_ksud module config set "$1" "$2" >/dev/null 2>&1
}

_vivo_file_config_get() {
  key=$1
  config_file=$MODDIR/config.prop
  if [ -f "$config_file" ]; then
    value=$(sed -n "s/^${key}=//p" "$config_file" | tail -n 1)
    case "$value" in
      0|1) printf '%s' "$value"; return ;;
    esac
  fi
  if [ "$key" = e2ee_enabled ] || [ "$key" = gpsu_enabled ]; then
    # 新配置项默认开启，保证升级后 e2ee 强开 / Google 更新屏蔽行为不被破坏；用户可通过 WebUI 显式关闭
    printf 1
    return
  fi
  printf 0
}

_vivo_file_config_set() {
  key=$1
  value=$2
  config_file=$MODDIR/config.prop
  temp_file=$MODDIR/.config.prop.tmp.$$
  if [ -f "$config_file" ]; then
    sed "/^${key}=/d" "$config_file" > "$temp_file" || return 1
  else
    : > "$temp_file" || return 1
  fi
  printf '%s=%s\n' "$key" "$value" >> "$temp_file" || return 1
  mv "$temp_file" "$config_file"
}

_vivo_persist_file_backend() {
  _vivo_backend_marker=$MODDIR/$VIVO_BACKEND_PREFERENCE_FILE
  _vivo_backend_marker_tmp=$MODDIR/$VIVO_BACKEND_PREFERENCE_FILE.tmp.$$
  printf '%s\n' file > "$_vivo_backend_marker_tmp" || return 1
  mv "$_vivo_backend_marker_tmp" "$_vivo_backend_marker" || return 1
  VIVO_CONFIG_BACKEND=file
  export VIVO_CONFIG_BACKEND
}

_vivo_has_persistent_file_backend() {
  _vivo_backend_marker=$MODDIR/$VIVO_BACKEND_PREFERENCE_FILE
  if [ -f "$_vivo_backend_marker" ] && [ "$(sed -n '1p' "$_vivo_backend_marker")" = file ]; then
    return 0
  fi
  return 1
}

select_config_backend() {
  requested_backend=${VIVO_CONFIG_BACKEND:-}
  case "$requested_backend" in
    file)
      export VIVO_CONFIG_BACKEND
      return
      ;;
    ksu) ;;
    '')
      if _vivo_has_persistent_file_backend; then
        VIVO_CONFIG_BACKEND=file
        export VIVO_CONFIG_BACKEND
        return
      fi
      if [ "${KSU:-}" != true ] \
        && { [ -n "${MAGISK_VER_CODE:-}" ] || [ "${MAGISK_VER:-}" = true ]; }; then
        VIVO_CONFIG_BACKEND=file
        export VIVO_CONFIG_BACKEND
        return
      fi
      ;;
    *) return 1 ;;
  esac

  if _vivo_run_ksud module config list >/dev/null 2>&1; then
    VIVO_CONFIG_BACKEND=ksu
  else
    VIVO_CONFIG_BACKEND=file
  fi
  export VIVO_CONFIG_BACKEND
}

initialize_config_backend() {
  select_config_backend || return 1
  [ "$VIVO_CONFIG_BACKEND" = ksu ] || return 0

  for key in ota_enabled space_enabled device_enabled device_ui_locked integrity_enabled e2ee_enabled gpsu_enabled; do
    value=$(_vivo_ksu_config_get "$key") || value=
    case "$value" in
      0|1)
        _vivo_file_config_set "$key" "$value" || return 1
        ;;
      *)
        value=$(_vivo_file_config_get "$key")
        _vivo_ksu_config_set "$key" "$value" || {
          _vivo_persist_file_backend || return 1
          return 0
        }
        ;;
    esac
  done
}

config_get() {
  key=$1
  _vivo_config_key_valid "$key" || return 1

  if [ "${VIVO_CONFIG_BACKEND:-file}" = ksu ]; then
    value=$(_vivo_ksu_config_get "$key") || {
      _vivo_file_config_get "$key"
      return
    }
    case "$value" in
      0|1) printf '%s' "$value" ;;
      *) _vivo_file_config_get "$key" ;;
    esac
    return
  fi

  _vivo_file_config_get "$key"
}

config_set() {
  key=$1
  value=$2
  _vivo_config_key_valid "$key" || return 1
  case "$value" in
    0|1) ;;
    *) return 1 ;;
  esac

  if [ "${VIVO_CONFIG_BACKEND:-file}" = ksu ]; then
    if _vivo_ksu_config_set "$key" "$value"; then
      _vivo_file_config_set "$key" "$value"
      return
    fi
    _vivo_persist_file_backend || return 1
  fi

  _vivo_file_config_set "$key" "$value"
}

render_system_prop() {
  version=${1:-"$(get_real_version)"}
  version=$(sanitize_single_line "$version")
  temp_file=$MODDIR/.system.prop.tmp.$$
  target_file=$MODDIR/system.prop
  VIVO_PROP_WARNING=
  export VIVO_PROP_WARNING

  : > "$temp_file" || return 1
  if [ "$(config_get ota_enabled)" = 1 ]; then
    # 版本号解析不出来时只跳过版本伪装，不能因为一个 prop 让整个模块安装/开关失效。
    # 主属性固定写入纯数字未来版本；各代 Funtouch / OriginOS 的同源属性按各自原格式伪装。
    _vivo_ota_transformed=
    _vivo_ota_source=$(getprop ro.vivo.product.version.incremental 2>/dev/null) || _vivo_ota_source=
    _vivo_ota_source=$(sanitize_single_line "$_vivo_ota_source")
    if [ -n "$_vivo_ota_source" ]; then
      _vivo_ota_transformed=$(transform_ota_version_numeric "$_vivo_ota_source") || _vivo_ota_transformed=
    fi
    if [ -z "$_vivo_ota_transformed" ] && [ -n "$version" ]; then
      _vivo_ota_transformed=$(transform_ota_version_numeric "$version") || _vivo_ota_transformed=
    fi
    if [ -n "$_vivo_ota_transformed" ]; then
      printf 'ro.vivo.product.version.incremental=%s\n' "$_vivo_ota_transformed" >> "$temp_file" || {
        rm -f "$temp_file"
        return 1
      }
      for _vivo_ota_prop in $VIVO_EXTRA_OTA_PROPS; do
        _vivo_ota_value=$(getprop "$_vivo_ota_prop" 2>/dev/null) || _vivo_ota_value=
        _vivo_ota_value=$(sanitize_single_line "$_vivo_ota_value")
        [ -n "$_vivo_ota_value" ] || continue
        if _vivo_ota_forged=$(transform_ota_version "$_vivo_ota_value"); then
          printf '%s=%s\n' "$_vivo_ota_prop" "$_vivo_ota_forged" >> "$temp_file" || {
            rm -f "$temp_file"
            return 1
          }
        fi
      done
    else
      VIVO_PROP_WARNING="无法识别系统版本号（${version:-空}），已跳过 OTA 版本伪装"
      export VIVO_PROP_WARNING
    fi
  fi
  if [ "$(config_get space_enabled)" = 1 ]; then
    printf '%s\n' 'ro.vendor.seed.notification.isEnable_2=0' >> "$temp_file" || return 1
  fi
  if [ "$(config_get device_enabled)" = 1 ]; then
    printf '%s\n' 'ro.vendor.seed.notification.isEnable_1=0' >> "$temp_file" || return 1
    printf '%s\n' 'ro.vendor.seed.notification.isEnable_3=0' >> "$temp_file" || return 1
  fi
  if [ "$(config_get integrity_enabled)" = 1 ]; then
    # 系统完整性伪装：将 root/解锁/调试等风控弱信号统一锁定为出厂安全值并防止回退，
    # 同时保证 seed 风险通知全部静默（对应云服务"设备存在安全风险"提示链路）。
    printf '%s\n' 'persist.sys.is_root=0' >> "$temp_file" || return 1
    printf '%s\n' 'ro.boot.verifiedbootstate=green' >> "$temp_file" || return 1
    printf '%s\n' 'ro.boot.veritymode=enforcing' >> "$temp_file" || return 1
    printf '%s\n' 'ro.boot.vbmeta.device_state=locked' >> "$temp_file" || return 1
    printf '%s\n' 'ro.boot.flash.locked=1' >> "$temp_file" || return 1
    printf '%s\n' 'ro.force.debuggable=0' >> "$temp_file" || return 1
    printf '%s\n' 'ro.debuggable=0' >> "$temp_file" || return 1
    printf '%s\n' 'ro.secure=1' >> "$temp_file" || return 1
    printf '%s\n' 'ro.build.type=user' >> "$temp_file" || return 1
    printf '%s\n' 'sys.verify.status=success' >> "$temp_file" || return 1
    # 与上面的分项开关去重，避免同一条 prop 写两遍
    if [ "$(config_get device_enabled)" != 1 ]; then
      printf '%s\n' 'ro.vendor.seed.notification.isEnable_1=0' >> "$temp_file" || return 1
      printf '%s\n' 'ro.vendor.seed.notification.isEnable_3=0' >> "$temp_file" || return 1
    fi
    if [ "$(config_get space_enabled)" != 1 ]; then
      printf '%s\n' 'ro.vendor.seed.notification.isEnable_2=0' >> "$temp_file" || return 1
    fi
  fi
  if [ "$(config_get e2ee_enabled)" = 1 ]; then
    # e2ee 强开（云空间/查找/密码箱）：zygisk 注入依据，
    # 由 WebUI「e2ee 强开」开关控制，注入把 DangrounsConfig 置空，豁免设备风险门禁。
    printf '%s\n' 'persist.vivo.e2ee_force=1' >> "$temp_file" || return 1
  fi
  mv "$temp_file" "$target_file"
}

reconcile_device_state() {
  device_state=${1:-"$(detect_device_status)"}
  current_device=$(config_get device_enabled)
  current_lock=$(config_get device_ui_locked)

  case "$device_state" in
    normal)
      desired_device=0
      desired_lock=1
      ;;
    abnormal)
      desired_device=$current_device
      desired_lock=0
      ;;
    unknown)
      desired_device=0
      desired_lock=1
      ;;
    *) return 1 ;;
  esac

  [ "$current_device" = "$desired_device" ] && [ "$current_lock" = "$desired_lock" ] && return 0
  config_set device_enabled "$desired_device" || return 1
  config_set device_ui_locked "$desired_lock" || return 1
  render_system_prop || return 1
  refresh_description
}

_vivo_get_first_prop() {
  for prop in "$@"; do
    value=$(getprop "$prop" 2>/dev/null)
    if [ -n "$value" ]; then
      sanitize_single_line "$value"
      return
    fi
  done
}

# 在机型表中按 品牌 + 型号/代号 查询展示名；同一键存在品牌差异时优先匹配品牌。
_vivo_lookup_model() {
  _vivo_lookup_file=$1
  _vivo_lookup_brand=$2
  _vivo_lookup_key=$3
  [ -f "$_vivo_lookup_file" ] || return 1
  _vivo_lookup_key=$(printf '%s' "$_vivo_lookup_key" | tr '[:lower:]' '[:upper:]')
  _vivo_lookup_tab=$(printf '\t')
  _vivo_lookup_matches=$(grep -F "$_vivo_lookup_tab$_vivo_lookup_key$_vivo_lookup_tab" "$_vivo_lookup_file" 2>/dev/null) || return 1
  [ -n "$_vivo_lookup_matches" ] || return 1
  if [ -n "$_vivo_lookup_brand" ]; then
    _vivo_lookup_match=$(printf '%s\n' "$_vivo_lookup_matches" | grep -F "$_vivo_lookup_brand$_vivo_lookup_tab" | head -n 1 | cut -f3-)
    if [ -n "$_vivo_lookup_match" ]; then
      printf '%s' "$_vivo_lookup_match"
      return 0
    fi
  fi
  _vivo_lookup_match=$(printf '%s\n' "$_vivo_lookup_matches" | grep -F "*$_vivo_lookup_tab" | head -n 1 | cut -f3-)
  [ -n "$_vivo_lookup_match" ] || return 1
  printf '%s' "$_vivo_lookup_match"
}

get_device_model() {
  _vivo_models_file=${VIVO_MODELS_FILE:-$MODDIR/lib/vivo-models.tsv}
  _vivo_brand=$(_vivo_get_first_prop ro.product.brand ro.vivo.product.brand ro.product.manufacturer)
  _vivo_brand=$(printf '%s' "$_vivo_brand" | tr '[:upper:]' '[:lower:]')
  _vivo_raw=
  # 依次尝试市场名、公开型号、固件代号与发布名；首个能命中的返回展示名。
  for _vivo_model_prop in \
    ro.vivo.market.name ro.product.marketname ro.product.model \
    ro.vivo.product.release.model ro.vivo.product.model ro.product.model.bbk \
    ro.vivo.product.release.name; do
    _vivo_model_value=$(_vivo_get_first_prop "$_vivo_model_prop")
    [ -n "$_vivo_model_value" ] || continue
    [ -n "$_vivo_raw" ] || _vivo_raw=$_vivo_model_value
    if _vivo_friendly=$(_vivo_lookup_model "$_vivo_models_file" "$_vivo_brand" "$_vivo_model_value"); then
      printf '%s' "$_vivo_friendly"
      return 0
    fi
  done
  [ -n "$_vivo_raw" ] || return 0
  case "$_vivo_raw" in
    I2404) printf '%s' 'iQOO Z10x (I2404)' ;;
    V2437) printf '%s' 'vivo T4x 5G (V2437)' ;;
    V2534) printf '%s' 'vivo Y31 Pro 5G (V2534)' ;;
    *) printf '%s' "$_vivo_raw" ;;
  esac
}

_vivo_root_environment() {
  if [ -x /data/adb/ksud ] || command -v ksud >/dev/null 2>&1; then
    printf KernelSU
  elif [ -f /data/adb/magisk/util_functions.sh ] || command -v magisk >/dev/null 2>&1; then
    printf Magisk
  else
    printf Unknown
  fi
}

description_symbol() {
  state=$1
  rule_enabled=$2

  case "$state" in
    normal) printf '∞' ;;
    abnormal)
      [ "$rule_enabled" = 1 ] && { printf '✅'; return; }
      printf '❌'
      ;;
    *) printf '❌' ;;
  esac
}

refresh_description() {
  device_status=$(detect_device_status)
  space_status=$(detect_space_status)
  model=$(get_device_model)
  version=$(get_real_version)
  [ -n "$model" ] || model=Unknown
  [ -n "$version" ] || version=Unknown
  ota_symbol='❌'
  [ "$(config_get ota_enabled)" = 1 ] && ota_symbol='✅'
  space_symbol=$(description_symbol "$space_status" "$(config_get space_enabled)")
  device_symbol=$(description_symbol "$device_status" "$(config_get device_enabled)")
  integrity_symbol='❌'
  [ "$(config_get integrity_enabled)" = 1 ] && integrity_symbol='✅'
  e2ee_symbol='❌'
  [ "$(config_get e2ee_enabled)" = 1 ] && e2ee_symbol='✅'
  gpsu_symbol='❌'
  [ "$(config_get gpsu_enabled)" = 1 ] && gpsu_symbol='✅'
  description="当前机型: $model | 系统版本: $version | OTA屏蔽: $ota_symbol | 数据空间屏蔽: $space_symbol | 设备异常屏蔽: $device_symbol | 完整性伪装: $integrity_symbol | e2ee强开: $e2ee_symbol | Google更新屏蔽: $gpsu_symbol"

  prop_file=$MODDIR/module.prop
  temp_file=$MODDIR/.module.prop.tmp.$$
  found_description=0
  : > "$temp_file" || return 1
  while IFS= read -r line || [ -n "$line" ]; do
    case "$line" in
      description=*)
        printf 'description=%s\n' "$description" >> "$temp_file" || return 1
        found_description=1
        ;;
      *) printf '%s\n' "$line" >> "$temp_file" || return 1 ;;
    esac
  done < "$prop_file"
  if [ "$found_description" != 1 ]; then
    rm -f "$temp_file"
    return 1
  fi
  mv "$temp_file" "$prop_file" || return 1

  if [ "${VIVO_CONFIG_BACKEND:-file}" = ksu ]; then
    _vivo_ksu_config_set override.description "$description" || {
      _vivo_persist_file_backend || return 1
    }
  fi
}

emit_status() {
  model=$(get_device_model)
  version=$(get_real_version)
  [ -n "$model" ] || model=Unknown
  [ -n "$version" ] || version=Unknown
  printf 'model=%s\n' "$model"
  printf 'version=%s\n' "$version"
  printf 'root=%s\n' "$(_vivo_root_environment)"
  printf 'ota=%s\n' "$(config_get ota_enabled)"
  printf 'space=%s\n' "$(config_get space_enabled)"
  printf 'space_status=%s\n' "$(detect_space_status)"
  printf 'device=%s\n' "$(config_get device_enabled)"
  printf 'device_status=%s\n' "$(detect_device_status)"
  printf 'device_ui_locked=%s\n' "$(config_get device_ui_locked)"
  printf 'integrity=%s\n' "$(config_get integrity_enabled)"
  printf 'e2ee=%s\n' "$(config_get e2ee_enabled)"
  printf 'gpsu=%s\n' "$(config_get gpsu_enabled)"
}
