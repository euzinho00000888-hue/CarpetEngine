package funkin.carpet.editors;

import haxe.ds.Vector;

/**
 * Auto Chart: builds a note chart straight from an audio file.
 *
 * Pipeline (all plain Haxe, no external tools):
 *   1. decode to mono and halve the sample rate (~22 kHz)
 *   2. short-time FFT (512 window, 256 hop, about 11.6 ms per frame)
 *   3. spectral flux in three bands (low / mid / high) -> onset strength
 *   4. adaptive-threshold peak picking
 *   5. BPM + beat phase from autocorrelation (or the BPM you type in)
 *   6. quantize onsets to a 16th-note grid, thin them out by difficulty
 *   7. lanes: low sounds -> left/down, high sounds -> up/right, avoiding long jacks
 *   8. optional sustains where the sound keeps ringing
 *
 * It does not understand music, so treat the result as a first draft and polish it in the chart editor.
 */
typedef AutoChartOptions =
{
  /** 0 = easy, 1 = normal, 2 = hard, 3 = insane. */
  var difficulty:Int;

  /** 0 = detect the BPM from the audio. */
  var bpm:Float;

  /** 0 = player only, 1 = alternate player / opponent every 2 measures, 2 = both sides play the same notes. */
  var sides:Int;

  var sustains:Bool;
  var seed:Int;
}

typedef AutoChartResult =
{
  var bpm:Float;

  /** Time of the first detected beat, in ms. */
  var offsetMs:Float;

  var notes:Array<Dynamic>;
  var durationMs:Float;
}

class AutoChart
{
  static inline var WIN:Int = 512;
  static inline var HOP:Int = 256;

  #if sys
  /**
   * Decodes a lime AudioBuffer (16 bit PCM) to mono floats at roughly 22 kHz.
   */
  public static function decodeMono(buffer:lime.media.AudioBuffer):Null<{samples:Vector<Float>, rate:Float}>
  {
    if (buffer == null || buffer.data == null || buffer.bitsPerSample != 16) return null;
    var bytes:haxe.io.Bytes = buffer.data.buffer;
    var base:Int = buffer.data.byteOffset;
    var channels:Int = buffer.channels < 1 ? 1 : buffer.channels;
    var totalFrames:Int = Std.int(buffer.data.length / (2 * channels));
    var decim:Int = Std.int(Math.max(1, Math.round(buffer.sampleRate / 22050)));
    var outLen:Int = Std.int(totalFrames / decim);
    var out:Vector<Float> = new Vector<Float>(outLen);
    var pos:Int = base;
    for (i in 0...outLen)
    {
      var acc:Float = 0;
      for (d in 0...decim)
      {
        for (c in 0...channels)
        {
          var v:Int = bytes.getUInt16(pos);
          if (v >= 32768) v -= 65536;
          acc += v;
          pos += 2;
        }
      }
      out[i] = acc / (32768.0 * channels * decim);
    }
    return {samples: out, rate: buffer.sampleRate / decim};
  }
  #end

  /** In-place radix-2 FFT. */
  static function fft(re:Vector<Float>, im:Vector<Float>, n:Int):Void
  {
    var j:Int = 0;
    for (i in 1...n)
    {
      var bit:Int = n >> 1;
      while ((j & bit) != 0)
      {
        j ^= bit;
        bit >>= 1;
      }
      j ^= bit;
      if (i < j)
      {
        var tr:Float = re[i];
        re[i] = re[j];
        re[j] = tr;
        var ti:Float = im[i];
        im[i] = im[j];
        im[j] = ti;
      }
    }
    var len:Int = 2;
    while (len <= n)
    {
      var ang:Float = -2 * Math.PI / len;
      var wr:Float = Math.cos(ang);
      var wi:Float = Math.sin(ang);
      var i:Int = 0;
      while (i < n)
      {
        var cr:Float = 1;
        var ci:Float = 0;
        for (k in 0...(len >> 1))
        {
          var a:Int = i + k;
          var b:Int = a + (len >> 1);
          var xr:Float = re[b] * cr - im[b] * ci;
          var xi:Float = re[b] * ci + im[b] * cr;
          re[b] = re[a] - xr;
          im[b] = im[a] - xi;
          re[a] += xr;
          im[a] += xi;
          var ncr:Float = cr * wr - ci * wi;
          ci = cr * wi + ci * wr;
          cr = ncr;
        }
        i += len;
      }
      len <<= 1;
    }
  }

  public static function generate(samples:Vector<Float>, rate:Float, opt:AutoChartOptions):AutoChartResult
  {
    var frames:Int = Std.int((samples.length - WIN) / HOP);
    if (frames < 16) return {bpm: opt.bpm > 0 ? opt.bpm : 120, offsetMs: 0, notes: [], durationMs: samples.length / rate * 1000};

    var frameSec:Float = HOP / rate;
    var binHz:Float = rate / WIN;
    var lowEnd:Int = Std.int(Math.max(2, Math.floor(250 / binHz)));
    var midEnd:Int = Std.int(Math.max(lowEnd + 1, Math.floor(2000 / binHz)));
    var highEnd:Int = Std.int(Math.min(WIN / 2 - 1, Math.floor(8000 / binHz)));

    var window:Vector<Float> = new Vector<Float>(WIN);
    for (i in 0...WIN)
      window[i] = 0.5 - 0.5 * Math.cos(2 * Math.PI * i / (WIN - 1));

    var re:Vector<Float> = new Vector<Float>(WIN);
    var im:Vector<Float> = new Vector<Float>(WIN);
    var prev:Vector<Float> = new Vector<Float>(WIN >> 1);

    var fLow:Vector<Float> = new Vector<Float>(frames);
    var fMid:Vector<Float> = new Vector<Float>(frames);
    var fHigh:Vector<Float> = new Vector<Float>(frames);
    var rms:Vector<Float> = new Vector<Float>(frames);

    for (f in 0...frames)
    {
      var start:Int = f * HOP;
      var e:Float = 0;
      for (i in 0...WIN)
      {
        var s:Float = samples[start + i];
        e += s * s;
        re[i] = s * window[i];
        im[i] = 0;
      }
      rms[f] = Math.sqrt(e / WIN);
      fft(re, im, WIN);
      var lo:Float = 0;
      var mi:Float = 0;
      var hi:Float = 0;
      for (b in 1...highEnd + 1)
      {
        // log-ish compression makes quiet passages count.
        var mag:Float = Math.log(1 + 40 * Math.sqrt(re[b] * re[b] + im[b] * im[b]));
        var d:Float = mag - prev[b];
        prev[b] = mag;
        if (d > 0)
        {
          if (b <= lowEnd) lo += d;
          else if (b <= midEnd) mi += d;
          else
            hi += d;
        }
      }
      fLow[f] = lo;
      fMid[f] = mi;
      fHigh[f] = hi;
    }

    // Normalize each band so one loud band doesn't hide the others.
    normalizeBand(fLow, frames);
    normalizeBand(fMid, frames);
    normalizeBand(fHigh, frames);

    var flux:Vector<Float> = new Vector<Float>(frames);
    for (f in 0...frames)
      flux[f] = fLow[f] * 1.0 + fMid[f] * 1.0 + fHigh[f] * 0.8;

    // ---- tempo and beat phase ----
    var bpm:Float = opt.bpm > 0 ? opt.bpm : estimateBpm(flux, frames, frameSec);
    var periodFrames:Float = 60.0 / bpm / frameSec;
    var phase:Float = bestPhase(flux, frames, periodFrames);
    var offsetMs:Float = (phase * frameSec + frameSec * 0.5) * 1000;

    // ---- peak picking ----
    var diff:Int = opt.difficulty < 0 ? 0 : (opt.difficulty > 3 ? 3 : opt.difficulty);
    var thrMul:Float = [1.7, 1.4, 1.15, 0.95][diff];
    var minGapSteps:Int = [4, 2, 1, 1][diff];
    var win:Int = Std.int(0.45 / frameSec);
    var cands:Array<{f:Int, strength:Float}> = [];
    for (f in 3...frames - 3)
    {
      var v:Float = flux[f];
      if (v <= 0) continue;
      var isPeak:Bool = true;
      for (k in -3...4)
      {
        if (k != 0 && flux[f + k] > v)
        {
          isPeak = false;
          break;
        }
      }
      if (!isPeak) continue;
      var from:Int = Std.int(Math.max(0, f - win));
      var to:Int = Std.int(Math.min(frames - 1, f + win));
      var mean:Float = 0;
      for (k in from...to + 1)
        mean += flux[k];
      mean /= (to - from + 1);
      var thr:Float = mean * thrMul + 0.05;
      if (v > thr) cands.push({f: f, strength: v / thr});
    }

    // ---- quantize to a 16th grid ----
    var stepMs:Float = 60000.0 / bpm / 4;
    var byStep:Map<Int, {f:Int, strength:Float}> = new Map();
    for (c in cands)
    {
      var t:Float = c.f * frameSec * 1000 + frameSec * 500;
      var step:Int = Math.round((t - offsetMs) / stepMs);
      if (step < 0) continue;
      if (diff == 0 && (step % 2) != 0) continue; // easy: 8th notes only
      var old = byStep.get(step);
      if (old == null || old.strength < c.strength) byStep.set(step, c);
    }
    var steps:Array<Int> = [for (k in byStep.keys()) k];
    steps.sort((a, b) -> Reflect.compare(byStep.get(b).strength, byStep.get(a).strength));
    var taken:Map<Int, Bool> = new Map();
    var accepted:Array<Int> = [];
    for (s in steps)
    {
      var ok:Bool = true;
      for (k in -(minGapSteps - 1)...minGapSteps)
      {
        if (taken.exists(s + k))
        {
          ok = false;
          break;
        }
      }
      if (ok)
      {
        taken.set(s, true);
        accepted.push(s);
      }
    }
    accepted.sort((a, b) -> a - b);

    // ---- lanes, sustains, sides ----
    var rng:Int = opt.seed != 0 ? opt.seed : 1337;
    function rand(n:Int):Int
    {
      rng = (haxe.Int32.mul(rng, 1103515245) + 12345) & 0x7FFFFFFF;
      return (rng >> 8) % n;
    }

    var notes:Array<Dynamic> = [];
    var lastLane:Int = -1;
    var lastRun:Int = 0;
    var lastStep:Int = -100;
    for (idx in 0...accepted.length)
    {
      var s:Int = accepted[idx];
      var c = byStep.get(s);
      var f:Int = c.f;

      // Which band drives this onset?
      var lo:Float = fLow[f] + fLow[f - 1] + fLow[f + 1];
      var mi:Float = fMid[f] + fMid[f - 1] + fMid[f + 1];
      var hi:Float = fHigh[f] + fHigh[f - 1] + fHigh[f + 1];
      var cand:Array<Int> = (lo >= mi && lo >= hi) ? [0, 1] : (hi >= mi ? [3, 2] : [1, 2]);
      var gap:Int = s - lastStep;
      var pool:Array<Int> = [for (l in cand) if (!(l == lastLane && (gap <= 2 || lastRun >= 2))) l];
      if (pool.length == 0) pool = [for (l in 0...4) if (l != lastLane) l];
      var lane:Int = pool[rand(pool.length)];
      if (lane == lastLane) lastRun++;
      else
        lastRun = 0;
      lastLane = lane;
      lastStep = s;

      var t:Float = offsetMs + s * stepMs;
      var side:Int = 0;
      if (opt.sides == 1) side = (Std.int(s / 32) % 2 == 1) ? 4 : 0;

      var note:Dynamic = {t: Math.round(t * 100) / 100, d: lane + side};

      // Sustain: sound keeps ringing for a while and nothing else happens.
      if (opt.sustains && diff <= 2)
      {
        var nextS:Int = idx + 1 < accepted.length ? accepted[idx + 1] : s + 64;
        var room:Int = nextS - s - 1;
        if (room >= 8)
        {
          var peak:Float = 0;
          for (k in 0...4)
            peak = Math.max(peak, rms[Std.int(Math.min(frames - 1, f + k))]);
          var endF:Int = f + 4;
          var maxF:Int = Std.int(Math.min(frames - 1, f + (room * stepMs / 1000) / frameSec));
          while (endF < maxF && rms[endF] > peak * 0.55)
            endF++;
          var lenMs:Float = (endF - f) * frameSec * 1000;
          var lenSteps:Int = Std.int(lenMs / stepMs);
          if (lenSteps >= 4 && lenSteps <= 16)
          {
            note.l = Math.round((lenSteps - 1) * stepMs * 100) / 100;
          }
        }
      }
      notes.push(note);

      // Hard+: a chord on very strong hits.
      if (diff == 3 && c.strength > 2.6)
      {
        var other:Int = (lane + 1 + rand(3)) % 4;
        notes.push({t: note.t, d: other + side});
      }
      if (opt.sides == 2)
      {
        notes.push({t: note.t, d: lane + 4});
        if (note.l != null) notes[notes.length - 1].l = note.l;
      }
    }

    return {bpm: bpm, offsetMs: offsetMs, notes: notes, durationMs: samples.length / rate * 1000};
  }

  /** Scales a band in place so its mean is 1. */
  static function normalizeBand(v:Vector<Float>, n:Int):Float
  {
    var sum:Float = 0;
    for (i in 0...n)
      sum += v[i];
    var mean:Float = sum / n;
    if (mean <= 1e-9) return 1;
    for (i in 0...n)
      v[i] /= mean;
    return mean;
  }

  static function estimateBpm(flux:Vector<Float>, n:Int, frameSec:Float):Float
  {
    var mean:Float = 0;
    for (i in 0...n)
      mean += flux[i];
    mean /= n;
    var x:Vector<Float> = new Vector<Float>(n);
    for (i in 0...n)
      x[i] = flux[i] - mean;

    function acf(lag:Float):Float
    {
      var l0:Int = Std.int(lag);
      var fr:Float = lag - l0;
      var a:Float = 0;
      var b:Float = 0;
      for (i in 0...n - l0 - 1)
      {
        a += x[i] * x[i + l0];
        b += x[i] * x[i + l0 + 1];
      }
      return (a * (1 - fr) + b * fr) / (n - l0);
    }

    var best:Float = 120;
    var bestScore:Float = -1e30;
    var bpm:Float = 70;
    while (bpm <= 190)
    {
      var lag:Float = 60.0 / bpm / frameSec;
      var score:Float = acf(lag) + 0.5 * acf(lag * 2) + 0.25 * acf(lag * 4);
      // Gentle preference for the usual 90..160 range.
      if (bpm >= 90 && bpm <= 160) score *= 1.1;
      if (score > bestScore)
      {
        bestScore = score;
        best = bpm;
      }
      bpm += 0.5;
    }
    return best;
  }

  static function bestPhase(flux:Vector<Float>, n:Int, period:Float):Float
  {
    var best:Float = 0;
    var bestScore:Float = -1e30;
    var p:Float = 0;
    while (p < period)
    {
      var score:Float = 0;
      var t:Float = p;
      while (t < n - 1)
      {
        score += flux[Math.round(t)];
        t += period;
      }
      if (score > bestScore)
      {
        bestScore = score;
        best = p;
      }
      p += 1;
    }
    return best;
  }
}
