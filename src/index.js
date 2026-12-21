// API do App de Encomendas - Cloudflare Worker + D1 (SQLite) + R2
const json = (data, status = 200) =>
  new Response(JSON.stringify(data), { status, headers: { "content-type": "application/json" } });
const id = () => crypto.randomUUID();

export default {
  async fetch(request, env) {
    const url = new URL(request.url);
    const path = url.pathname;

    if (path.startsWith("/api/")) {
      try {
        return await api(request, env, path);
      } catch (e) {
        return json({ erro: String(e.message || e) }, 500);
      }
    }
    return env.ASSETS.fetch(request);
  },
};

async function api(request, env, path) {
  const db = env.DB;
  const body = request.method === "POST" ? await request.json().catch(() => ({})) : {};

  // Primeira execucao: cadastra condominio + administrador
  if (path === "/api/primeira-execucao" && request.method === "POST") {
    const { condominio, administrador } = body;
    const condId = id(), userId = id();
    await db.batch([
      db.prepare("INSERT INTO condominios (id,nome,slug,endereco,cidade,uf,cep) VALUES (?,?,?,?,?,?,?)")
        .bind(condId, condominio.nome, condominio.slug, condominio.endereco || null, condominio.cidade || null, condominio.uf || null, condominio.cep || null),
      db.prepare("INSERT INTO usuarios (id,email,nome,telefone) VALUES (?,?,?,?) ON CONFLICT(email) DO NOTHING")
        .bind(userId, administrador.email, administrador.nome, administrador.telefone || null),
    ]);
    const user = await db.prepare("SELECT id FROM usuarios WHERE email=?").bind(administrador.email).first();
    const caixaId = id();
    await db.batch([
      db.prepare("INSERT OR IGNORE INTO administradores (condominio_id,usuario_id) VALUES (?,?)").bind(condId, user.id),
      db.prepare("INSERT INTO caixas (id,condominio_id,nome,local,token_hash) VALUES (?,?,?,?,?)")
        .bind(caixaId, condId, "Caixa de encomendas", "Entrada do condomínio", id()),
    ]);
    return json({ condominio_id: condId, usuario_id: user.id, caixa_id: caixaId }, 201);
  }

  if (path === "/api/condominios" && request.method === "GET") {
    const { results } = await db.prepare("SELECT * FROM condominios WHERE ativo=1").all();
    return json(results);
  }

  const v = path.match(/^\/api\/condominios\/([^/]+)\/validacao$/);
  if (v && request.method === "POST") {
    const status = body.validacao === "aprovado" ? "aprovado" : "recusado";
    await db.prepare("UPDATE condominios SET status=?, validado_em=datetime('now') WHERE id=?")
      .bind(status, v[1]).run();
    return json({ condominio_id: v[1], status });
  }

  const m = path.match(/^\/api\/condominios\/([^/]+)\/(blocos|unidades|encomendas|administradores|caixas)$/);
  if (m) {
    const [, condId, recurso] = m;
    if (request.method === "GET") {
      // Caixas sem o token_hash: o entregador só precisa do id.
      const sql = recurso === "caixas"
        ? "SELECT id,condominio_id,nome,local,compartimentos,ativo FROM caixas WHERE condominio_id=? AND ativo=1"
        : `SELECT * FROM ${recurso} WHERE condominio_id=?`;
      const { results } = await db.prepare(sql).bind(condId).all();
      return json(results);
    }
    if (request.method === "POST" && recurso === "blocos") {
      const bid = id();
      await db.prepare("INSERT INTO blocos (id,condominio_id,nome) VALUES (?,?,?)").bind(bid, condId, body.nome).run();
      return json({ id: bid }, 201);
    }
    if (request.method === "POST" && recurso === "unidades") {
      const uid = id();
      await db.prepare("INSERT INTO unidades (id,condominio_id,bloco_id,numero) VALUES (?,?,?,?)")
        .bind(uid, condId, body.bloco_id, body.numero).run();
      return json({ id: uid }, 201);
    }
    if (request.method === "POST" && recurso === "encomendas") {
      // Sem caixa_id no corpo, usa a caixa ativa do condomínio.
      if (!body.caixa_id) {
        const cx = await db.prepare("SELECT id FROM caixas WHERE condominio_id=? AND ativo=1 LIMIT 1").bind(condId).first();
        if (!cx) return json({ erro: "caixa nao encontrada para este condominio" }, 400);
        body.caixa_id = cx.id;
      }
      const eid = id();
      let foto = null;
      if (body.foto_base64 && env.FOTOS) {
        foto = `${condId}/${eid}.jpg`;
        const bytes = Uint8Array.from(atob(body.foto_base64), (c) => c.charCodeAt(0));
        await env.FOTOS.put(foto, bytes, { httpMetadata: { contentType: "image/jpeg" } });
      }
      await db.prepare("INSERT INTO encomendas (id,condominio_id,caixa_id,unidade_id,compartimento,foto_r2) VALUES (?,?,?,?,?,?)")
        .bind(eid, condId, body.caixa_id, body.unidade_id, body.compartimento || 1, foto).run();
      return json({ id: eid, foto_r2: foto }, 201);
    }
  }

  return json({ erro: "rota nao encontrada" }, 404);
}
