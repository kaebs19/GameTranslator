// Umbrella header for Swift.
// The library is built with mbedtls, which changes the size of ChiakiECDH inside ChiakiSession.
// Swift must see the same layout, or the memory it allocates for chiaki is too small.
#ifndef CHIAKI_LIB_ENABLE_MBEDTLS
#define CHIAKI_LIB_ENABLE_MBEDTLS 1
#endif
#include <chiaki/common.h>
#include <chiaki/log.h>
#include <chiaki/discovery.h>
#include <chiaki/discoveryservice.h>
#include <chiaki/regist.h>
#include <chiaki/session.h>
#include <chiaki/controller.h>
#include <chiaki/video.h>
#include <chiaki/base64.h>

// Sizes as the library was compiled; Swift checks them against its own view of the headers.
size_t gt_chiaki_session_size(void);
size_t gt_chiaki_regist_size(void);
size_t gt_chiaki_log_size(void);
size_t gt_chiaki_connect_info_size(void);
