const projectUrl = 'https://tvefxpmmasoirdypjckq.supabase.co';

export function coffeeArchive(publicKey, writerProof) {
  if (!publicKey || !writerProof) throw new Error('Missing coffee archive configuration');
  async function request(path, { guest, body } = {}) {
    const response = await fetch(projectUrl + path, {
      method: body ? 'POST' : 'GET',
      headers: {
        apikey: publicKey, 'Content-Type': 'application/json',
        ...(guest ? { Authorization: 'Bearer ' + guest } : {}),
      },
      redirect: 'error', signal: AbortSignal.timeout(10000),
      ...(body ? { body: JSON.stringify(body) } : {}),
    });
    if (!response.ok) throw new Error('Coffee archive HTTP ' + response.status);
    const text = await response.text();
    return text ? JSON.parse(text) : null;
  }
  return {
    async owner(guest) {
      if (typeof guest !== 'string' || !guest || guest.length > 10000) return null;
      const user = await request('/auth/v1/user', { guest });
      await request('/rest/v1/rpc/atlas_wallet',{guest,body:{action:'view'}});
      return user.id;
    },
    reserve(guest, requested, job, fingerprint, feature='coffee', spend=false) {
      return request('/rest/v1/rpc/atlas_reserve_reading', {
        guest, body: {proof: writerProof, requested, job, fingerprint, feature, spend},
      });
    },
    async findRequest(guest, requested) {
      const rows = await request('/rest/v1/coffee_requests?select=job_id,request_hash&request_id=eq.' +
        encodeURIComponent(requested), { guest });
      return rows[0];
    },
    finish(job) {
      return request('/rest/v1/rpc/finish_coffee', {
        body: {proof: writerProof, job: job.id, outcome: job.state,
          payload: job.state === 'completed' ? job.result : null},
      });
    },
    reopen(job) {
      return request('/rest/v1/rpc/reopen_coffee', {
        body: {proof: writerProof, job},
      });
    },
    async status(guest, id) {
      const rows = await request('/rest/v1/coffee_requests?select=state,answer,created_at&job_id=eq.' +
        encodeURIComponent(id), { guest });
      return rows[0];
    },
  };
}
