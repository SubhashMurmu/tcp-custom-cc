#ifndef _MYCC_CONFIG_H
#define _MYCC_CONFIG_H
#define MYCC_INIT_CWND          10
#define MYCC_MIN_CWND           4
#define MYCC_MAX_CWND           65535
#define MYCC_BETA_SCALE         1024
#define MYCC_BETA_NUM           717
#define MYCC_RTT_THRESH_SCALE   1024
#define MYCC_RTT_THRESH_NUM     256
#define MYCC_RTT_SCALE_SLOW     512
#define MYCC_RTT_SCALE_FAST     1536
#define MYCC_RTT_WIN_SECS       10
#define MYCC_SS_RTT_THRESH      128
#define MYCC_NAME               "mycc"
#endif
