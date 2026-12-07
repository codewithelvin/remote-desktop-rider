use std::time::{Duration, Instant};

pub const PROBE_FRAMES: usize = WARMUP_FRAMES + TIMED_FRAMES;
const WARMUP_FRAMES: usize = 3;
const TIMED_FRAMES: usize = 20;
const PERCENTILE: f64 = 0.95;

pub struct ProbeClock {
    period: Duration,
    submitted: [Option<Instant>; PROBE_FRAMES],
    latency: [Option<Duration>; PROBE_FRAMES],
}

impl ProbeClock {
    pub fn new(period: Duration) -> Self {
        Self { period, submitted: [None; PROBE_FRAMES], latency: [None; PROBE_FRAMES] }
    }

    pub fn submitted(&mut self, frame: usize, at: Instant) {
        self.submitted[frame] = Some(at);
    }

    pub fn arrived(&mut self, frame: usize, during_call: usize, at: Instant) {
        if let Some(Some(sent)) = self.submitted.get(frame).copied() {
            self.latency[frame] = Some(frame_latency(at - sent, during_call.saturating_sub(frame), self.period));
        }
    }

    pub fn p95(&self, end: Instant) -> Duration {
        let samples = (WARMUP_FRAMES..PROBE_FRAMES)
            .map(|frame| match (self.latency[frame], self.submitted[frame]) {
                (Some(d), _) => d,
                (None, Some(sent)) => frame_latency(end - sent, PROBE_FRAMES - frame, self.period),
                (None, None) => Duration::MAX,
            })
            .collect();
        percentile(samples)
    }
}

fn frame_latency(elapsed: Duration, calls_later: usize, period: Duration) -> Duration {
    elapsed.max(period * u32::try_from(calls_later).unwrap_or(u32::MAX))
}

fn percentile(mut samples: Vec<Duration>) -> Duration {
    samples.sort_unstable();
    let rank = (samples.len() as f64 * PERCENTILE).ceil() as usize;
    samples.get(rank.saturating_sub(1)).copied().unwrap_or(Duration::MAX)
}

pub fn fastest<T: Copy>(measured: &[(T, Duration)]) -> Option<T> {
    measured.iter().min_by_key(|(_, d)| *d).map(|(c, _)| *c)
}

#[cfg(test)]
mod tests {
    use super::*;

    const PERIOD: Duration = Duration::from_millis(16);

    fn ms(v: u64) -> Duration {
        Duration::from_millis(v)
    }

    #[test]
    fn the_fastest_encoder_wins_not_the_first_listed() {
        let measured = [("listed first", ms(38)), ("second", ms(6)), ("third", ms(9))];
        assert_eq!(fastest(&measured), Some("second"));
    }

    #[test]
    fn nothing_measured_picks_nothing() {
        assert_eq!(fastest::<u8>(&[]), None);
    }

    #[test]
    fn a_frame_that_comes_out_one_call_late_costs_a_frame_period() {
        assert_eq!(frame_latency(ms(2), 1, PERIOD), PERIOD);
        assert_eq!(frame_latency(ms(30), 1, PERIOD), ms(30));
        assert_eq!(frame_latency(ms(3), 0, PERIOD), ms(3));
    }

    #[test]
    fn p95_ignores_the_single_worst_of_twenty() {
        let mut v: Vec<Duration> = (1..=19).map(ms).collect();
        v.push(ms(500));
        assert_eq!(percentile(v), ms(19));
    }

    #[test]
    fn warmup_frame_is_not_counted_and_frames_left_inside_count_as_slow() {
        let start = Instant::now();
        let mut clock = ProbeClock::new(PERIOD);
        for frame in 0..PROBE_FRAMES {
            let at = start + PERIOD * frame as u32;
            clock.submitted(frame, at);
            let took = if frame < WARMUP_FRAMES { ms(900) } else { ms(4) };
            if frame + 2 < PROBE_FRAMES {
                clock.arrived(frame, frame, at + took);
            }
        }
        let p95 = clock.p95(start + PERIOD * PROBE_FRAMES as u32);
        assert!(p95 >= PERIOD, "frames still inside the encoder must count: {p95:?}");
        assert!(p95 < ms(900), "the warm-up frame must not count: {p95:?}");
    }
}
