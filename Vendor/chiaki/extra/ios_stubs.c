// Game Translator: chiaki-ng is used on the home network only. Remote connection over the
// internet (PSN holepunching) needs curl, json-c, libevent and miniupnpc and is not built;
// these stand-ins are never reached because no holepunch session is ever created.
#include <netinet/in.h>
#include <arpa/inet.h>
#include <chiaki/remote/holepunch.h>
#include "aia.h"
#include <string.h>
#include <chiaki/session.h>
#include <chiaki/regist.h>
#include <chiaki/log.h>

ChiakiErrorCode chiaki_aia_init(void) { return CHIAKI_ERR_SUCCESS; }
void chiaki_aia_fini(void) {}

CHIAKI_EXPORT ChiakiHolepunchRegistInfo chiaki_get_regist_info(ChiakiHolepunchSession session)
{
	(void)session;
	ChiakiHolepunchRegistInfo info;
	memset(&info, 0, sizeof(info));
	return info;
}
CHIAKI_EXPORT void chiaki_get_ps_selected_addr(ChiakiHolepunchSession session, char *ps_ip) { (void)session; if(ps_ip) ps_ip[0] = '\0'; }
CHIAKI_EXPORT uint16_t chiaki_get_ps_ctrl_port(ChiakiHolepunchSession session) { (void)session; return 0; }
CHIAKI_EXPORT chiaki_socket_t *chiaki_get_holepunch_sock(ChiakiHolepunchSession session, ChiakiHolepunchPortType type) { (void)session; (void)type; return NULL; }
CHIAKI_EXPORT ChiakiErrorCode holepunch_session_create_offer(ChiakiHolepunchSession session) { (void)session; return CHIAKI_ERR_UNKNOWN; }
CHIAKI_EXPORT ChiakiErrorCode chiaki_holepunch_session_punch_hole(ChiakiHolepunchSession session, ChiakiHolepunchPortType port_type) { (void)session; (void)port_type; return CHIAKI_ERR_UNKNOWN; }
CHIAKI_EXPORT void chiaki_holepunch_session_fini(ChiakiHolepunchSession session) { (void)session; }

// Layout check (see CChiaki.h).
size_t gt_chiaki_session_size(void) { return sizeof(ChiakiSession); }
size_t gt_chiaki_regist_size(void) { return sizeof(ChiakiRegist); }
size_t gt_chiaki_log_size(void) { return sizeof(ChiakiLog); }
size_t gt_chiaki_connect_info_size(void) { return sizeof(ChiakiConnectInfo); }
