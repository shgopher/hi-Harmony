// entry/src/main/cpp/napi_init.cpp
#include "napi/native_api.h"
#include <hilog/log.h>
#include <multimedia/image_framework/image/pixelmap_native.h>
#include <native_effect/effect_filter.h>

namespace {
constexpr int32_t FILTER_GRAY = 0;
constexpr int32_t FILTER_BRIGHT = 1;
constexpr int32_t FILTER_INVERT = 2;

napi_value ApplyFilter(napi_env env, napi_callback_info info) {
  size_t argc = 2;
  napi_value args[2] = {nullptr, nullptr};
  if (napi_get_cb_info(env, info, &argc, args, nullptr, nullptr) != napi_ok || argc < 2) {
    napi_throw_error(env, nullptr, "applyFilter expects (PixelMap, type)");
    return nullptr;
  }

  OH_PixelmapNative *src = nullptr;
  if (OH_PixelmapNative_ConvertPixelmapNativeFromNapi(env, args[0], &src) != IMAGE_SUCCESS || src == nullptr) {
    napi_throw_error(env, nullptr, "argument 0 is not a PixelMap");
    return nullptr;
  }

  int32_t type = FILTER_GRAY;
  napi_get_value_int32(env, args[1], &type);

  OH_Filter *filter = nullptr;
  EffectErrorCode code = OH_Filter_CreateEffect(src, &filter);
  if (code != EFFECT_SUCCESS || filter == nullptr) {
    napi_throw_error(env, nullptr, "OH_Filter_CreateEffect failed");
    return nullptr;
  }

  switch (type) {
    case FILTER_BRIGHT:
      code = OH_Filter_Brighten(filter, 0.7f);
      break;
    case FILTER_INVERT:
      code = OH_Filter_Invert(filter);
      break;
    default:
      code = OH_Filter_GrayScale(filter);
      break;
  }
  if (code != EFFECT_SUCCESS) {
    OH_Filter_Release(filter);
    napi_throw_error(env, nullptr, "filter effect failed");
    return nullptr;
  }

  OH_PixelmapNative *out = nullptr;
  code = OH_Filter_GetEffectPixelMap(filter, &out);
  OH_Filter_Release(filter);
  if (code != EFFECT_SUCCESS || out == nullptr) {
    napi_throw_error(env, nullptr, "OH_Filter_GetEffectPixelMap failed");
    return nullptr;
  }

  napi_value result = nullptr;
  if (OH_PixelmapNative_ConvertPixelmapNativeToNapi(env, out, &result) != IMAGE_SUCCESS) {
    OH_PixelmapNative_Release(out);
    napi_throw_error(env, nullptr, "ConvertPixelmapNativeToNapi failed");
    return nullptr;
  }
  return result;
}

napi_value Init(napi_env env, napi_value exports) {
  napi_value gray = nullptr;
  napi_value bright = nullptr;
  napi_value invert = nullptr;
  napi_create_int32(env, FILTER_GRAY, &gray);
  napi_create_int32(env, FILTER_BRIGHT, &bright);
  napi_create_int32(env, FILTER_INVERT, &invert);

  napi_property_descriptor desc[] = {
    {"applyFilter", nullptr, ApplyFilter, nullptr, nullptr, nullptr, napi_default, nullptr},
    {"FILTER_GRAY", nullptr, nullptr, nullptr, nullptr, gray, napi_default, nullptr},
    {"FILTER_BRIGHT", nullptr, nullptr, nullptr, nullptr, bright, napi_default, nullptr},
    {"FILTER_INVERT", nullptr, nullptr, nullptr, nullptr, invert, napi_default, nullptr},
  };
  napi_define_properties(env, exports, sizeof(desc) / sizeof(desc[0]), desc);
  return exports;
}
} // namespace

static napi_module filterModule = {
  .nm_version = 1,
  .nm_flags = 0,
  .nm_filename = nullptr,
  .nm_register_func = Init,
  .nm_modname = "imagefilter",
  .nm_priv = nullptr,
  .reserved = {0},
};

extern "C" __attribute__((constructor)) void RegisterFilterModule(void) {
  napi_module_register(&filterModule);
}
