import { EventEmitter } from 'node:events';

/** A PriceService stand-in with a fixed snapshot. */
export function fakePrices(assets = {}) {
  const prices = new EventEmitter();
  prices.snapshot = {
    updatedAt: '2026-12-18T10:00:00.000Z',
    usdEgp: 50,
    world: { goldOunceUsd: 3110.35, silverOunceUsd: 31.1035, asOf: '2026-12-18T10:00:00Z' },
    localAsOf: null,
    assets: {
      gold21: { buy: 5100, sell: 5000, ref: 4375 },
      USD: { buy: 50.5, sell: 49.5, ref: 50 },
      EUR: { buy: null, sell: null, ref: 55 },
      ...assets,
    },
  };
  prices.quote = (id) => prices.snapshot.assets[id] ?? null;
  return prices;
}

/** A Messages API response body. */
export function message(content, stop_reason = 'end_turn') {
  return {
    id: `msg_${Math.random().toString(36).slice(2)}`,
    type: 'message',
    role: 'assistant',
    model: 'claude-opus-5-5',
    content,
    stop_reason,
    stop_sequence: null,
    usage: { input_tokens: 10, output_tokens: 10 },
  };
}

/** A fetch that answers Claude API calls from a script and records requests. */
export function scriptedFetch(responses) {
  const requests = [];
  const fn = async (url, init) => {
    requests.push({ url: String(url), headers: init.headers, body: JSON.parse(init.body) });
    const next = responses.shift();
    if (!next) throw new Error('no scripted response left');
    const { status = 200, body } = next.status ? next : { body: next };
    return new Response(JSON.stringify(body), {
      status,
      headers: { 'content-type': 'application/json', 'request-id': 'req_test' },
    });
  };
  fn.requests = requests;
  return fn;
}
