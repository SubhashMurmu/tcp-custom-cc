#ifndef _TCP_MYCC_H
#define _TCP_MYCC_H

#include <linux/types.h>
#include <net/tcp.h>

#include "../include/config.h"

struct mycc_data {
	u32 rtt_min_us;
  u32 rtt_latest_us;
  u32 rtt_cnt;
	u32 last_cwnd;
  u32 epoch_start;
  u8  rtt_above_thresh;
  u8  in_slow_start_exit;
};

static inline struct mycc_data *mycc_ca(struct sock *sk)
{
	return (struct mycc_data *)inet_csk_ca(sk);
}

static inline u32 mycc_scale(u32 val, u32 num)
{
	return (u32)(((u64)val * num) >> 10);
}

static inline int mycc_rtt_above_threshold(const struct mycc_data *ca)
{
	u32 thresh;

	if (ca->rtt_min_us == 0 || ca->rtt_latest_us == 0)
		return 0;

	thresh = ca->rtt_min_us +
		 mycc_scale(ca->rtt_min_us, MYCC_RTT_THRESH_NUM);

	return ca->rtt_latest_us > thresh;
}

static inline u32 mycc_clamp_cwnd(u32 cwnd)
{
	if (cwnd < MYCC_MIN_CWND)
		return MYCC_MIN_CWND;
	if (cwnd > MYCC_MAX_CWND)
		return MYCC_MAX_CWND;
	return cwnd;
}

#endif
