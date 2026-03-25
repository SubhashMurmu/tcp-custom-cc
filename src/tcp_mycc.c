
#include <linux/module.h>
#include <linux/kernel.h>
#include <linux/init.h>
#include <linux/jiffies.h>
#include <net/tcp.h>

#include "tcp_mycc.h"
static void mycc_init(struct sock *sk)
{
	struct tcp_sock *tp = tcp_sk(sk);
	struct mycc_data *ca = mycc_ca(sk);

		tcp_snd_cwnd_set(tp, MYCC_INIT_CWND);

	ca->rtt_min_us         = 0;
  ca->rtt_latest_us      = 0;
	ca->rtt_cnt            = 0;
	ca->last_cwnd          = 0;
	ca->epoch_start        = tcp_jiffies32;
	ca->rtt_above_thresh   = 0;
	ca->in_slow_start_exit = 0;
}

static u32 mycc_ssthresh(struct sock *sk)
{
	const struct tcp_sock *tp = tcp_sk(sk);
	struct mycc_data *ca = mycc_ca(sk);
	u32 cwnd = tcp_snd_cwnd(tp);
	u32 new_ssthresh;

		ca->last_cwnd = cwnd;

		new_ssthresh = mycc_scale(cwnd, MYCC_BETA_NUM);

	return max(new_ssthresh, (u32)MYCC_MIN_CWND);
}

static void mycc_cong_avoid(struct sock *sk, u32 ack, u32 acked)
{
	struct tcp_sock *tp = tcp_sk(sk);
	struct mycc_data *ca = mycc_ca(sk);
	u32 cwnd = tcp_snd_cwnd(tp);

	if (!tcp_is_cwnd_limited(sk))
		return;
	if (tcp_in_slow_start(tp)) {
    if (ca->rtt_min_us && ca->rtt_latest_us) {
			u32 ss_thresh_rtt = ca->rtt_min_us +
				mycc_scale(ca->rtt_min_us, MYCC_SS_RTT_THRESH);

			if (ca->rtt_latest_us > ss_thresh_rtt) {
				tp->snd_ssthresh = cwnd;
				ca->in_slow_start_exit = 1;
				goto cong_avoidance;
			}
		}

		acked = tcp_slow_start(tp, acked);
		if (!acked)
			return;
	}

cong_avoidance:
	{
		u32 scale;
		u32 incr;

		if (mycc_rtt_above_threshold(ca)) {
			scale = MYCC_RTT_SCALE_SLOW;
			ca->rtt_above_thresh = 1;
		} else {
			scale = MYCC_RTT_SCALE_FAST;
			ca->rtt_above_thresh = 0;
		}
		incr = (u32)(((u64)acked * scale) >> 10);
		tcp_cong_avoid_ai(tp, cwnd, incr);
	}

	tcp_snd_cwnd_set(tp, mycc_clamp_cwnd(tcp_snd_cwnd(tp)));
}

static u32 mycc_undo_cwnd(struct sock *sk)
{
	const struct mycc_data *ca = mycc_ca(sk);
	const struct tcp_sock *tp = tcp_sk(sk);

	return max(tcp_snd_cwnd(tp), ca->last_cwnd);
}

static void mycc_pkts_acked(struct sock *sk,
			    const struct ack_sample *sample)
{
	struct mycc_data *ca = mycc_ca(sk);
	u32 rtt_us;

	if (sample->rtt_us <= 0)
		return;

	rtt_us = (u32)sample->rtt_us;
	ca->rtt_latest_us = rtt_us;
	ca->rtt_cnt++;

	if (ca->rtt_min_us == 0 || rtt_us < ca->rtt_min_us)
		ca->rtt_min_us = rtt_us;

	if (jiffies_to_msecs(tcp_jiffies32 - ca->epoch_start) >
	    MYCC_RTT_WIN_SECS * 1000u) {
		ca->rtt_min_us  = rtt_us;
		ca->epoch_start = tcp_jiffies32;
	}
}
static struct tcp_congestion_ops mycc_ops __read_mostly = {
	.init       = mycc_init,
	.ssthresh   = mycc_ssthresh,
	.cong_avoid = mycc_cong_avoid,
	.undo_cwnd  = mycc_undo_cwnd,
	.pkts_acked = mycc_pkts_acked,

	.owner      = THIS_MODULE,
	.name       = MYCC_NAME,
};

static int __init mycc_module_init(void)
{
	BUILD_BUG_ON(sizeof(struct mycc_data) > ICSK_CA_PRIV_SIZE);

	pr_info("mycc: hybrid RTT-aware congestion control loaded\n");
	return tcp_register_congestion_control(&mycc_ops);
}

static void __exit mycc_module_exit(void)
{
	tcp_unregister_congestion_control(&mycc_ops);
	pr_info("mycc: congestion control unloaded\n");
}

module_init(mycc_module_init);
module_exit(mycc_module_exit);

MODULE_AUTHOR("Custom CC Project");
MODULE_LICENSE("GPL");
MODULE_DESCRIPTION("Hybrid loss-based & RTT-aware TCP congestion control");
MODULE_VERSION("1.0");
