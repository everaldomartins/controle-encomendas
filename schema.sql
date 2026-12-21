-- App de Encomendas multi-condominios - Cloudflare D1 (SQLite)
PRAGMA foreign_keys = ON;

CREATE TABLE condominios (
  id TEXT PRIMARY KEY,
  nome TEXT NOT NULL,
  slug TEXT NOT NULL UNIQUE,
  endereco TEXT,
  cidade TEXT, uf TEXT, cep TEXT,
  plano TEXT NOT NULL DEFAULT 'piloto',
  status TEXT NOT NULL DEFAULT 'aguardando_validacao', -- aguardando_validacao | aprovado | recusado | suspenso
  validado_por TEXT REFERENCES usuarios(id),
  validado_em TEXT,
  ativo INTEGER NOT NULL DEFAULT 1,
  criado_em TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE blocos (
  id TEXT PRIMARY KEY,
  condominio_id TEXT NOT NULL REFERENCES condominios(id),
  nome TEXT NOT NULL,
  ativo INTEGER NOT NULL DEFAULT 1,
  UNIQUE(condominio_id, nome)
);

CREATE TABLE unidades (
  id TEXT PRIMARY KEY,
  condominio_id TEXT NOT NULL REFERENCES condominios(id),
  bloco_id TEXT NOT NULL REFERENCES blocos(id),
  numero TEXT NOT NULL,
  ativo INTEGER NOT NULL DEFAULT 1,
  UNIQUE(bloco_id, numero)
);

CREATE TABLE usuarios (
  id TEXT PRIMARY KEY,
  google_sub TEXT UNIQUE,
  email TEXT NOT NULL UNIQUE,
  nome TEXT,
  telefone TEXT,
  criado_em TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE moradores (
  id TEXT PRIMARY KEY,
  condominio_id TEXT NOT NULL REFERENCES condominios(id),
  unidade_id TEXT NOT NULL REFERENCES unidades(id),
  usuario_id TEXT NOT NULL REFERENCES usuarios(id),
  papel TEXT NOT NULL DEFAULT 'morador', -- titular | morador
  status TEXT NOT NULL DEFAULT 'pendente', -- pendente | aprovado | revogado
  convidado_por TEXT REFERENCES usuarios(id),
  aprovado_por TEXT REFERENCES usuarios(id),
  criado_em TEXT NOT NULL DEFAULT (datetime('now')),
  UNIQUE(unidade_id, usuario_id)
);

CREATE TABLE administradores (
  condominio_id TEXT NOT NULL REFERENCES condominios(id),
  usuario_id TEXT NOT NULL REFERENCES usuarios(id),
  papel TEXT NOT NULL DEFAULT 'administrador',
  PRIMARY KEY(condominio_id, usuario_id)
);

CREATE TABLE caixas (
  id TEXT PRIMARY KEY,
  condominio_id TEXT NOT NULL REFERENCES condominios(id),
  nome TEXT NOT NULL,
  local TEXT,
  token_hash TEXT NOT NULL,
  compartimentos INTEGER NOT NULL DEFAULT 1,
  ultimo_heartbeat TEXT,
  firmware TEXT,
  ativo INTEGER NOT NULL DEFAULT 1
);

CREATE TABLE encomendas (
  id TEXT PRIMARY KEY,
  condominio_id TEXT NOT NULL REFERENCES condominios(id),
  caixa_id TEXT NOT NULL REFERENCES caixas(id),
  unidade_id TEXT NOT NULL REFERENCES unidades(id),
  compartimento INTEGER NOT NULL DEFAULT 1,
  foto_r2 TEXT,
  status TEXT NOT NULL DEFAULT 'aguardando', -- aguardando | retirada | expirada
  depositada_em TEXT NOT NULL DEFAULT (datetime('now')),
  retirada_em TEXT,
  retirada_por TEXT REFERENCES usuarios(id)
);

CREATE TABLE aberturas (
  id TEXT PRIMARY KEY,
  condominio_id TEXT NOT NULL REFERENCES condominios(id),
  caixa_id TEXT NOT NULL REFERENCES caixas(id),
  encomenda_id TEXT REFERENCES encomendas(id),
  usuario_id TEXT REFERENCES usuarios(id),
  origem TEXT NOT NULL, -- morador | administrador | link_unico
  resultado TEXT NOT NULL, -- aberta | negada | offline | timeout
  criado_em TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE eventos_caixa (
  id TEXT PRIMARY KEY,
  caixa_id TEXT NOT NULL REFERENCES caixas(id),
  tipo TEXT NOT NULL, -- heartbeat | porta_aberta | deposito | falha_sensor | bateria_baixa
  detalhes TEXT,
  criado_em TEXT NOT NULL DEFAULT (datetime('now'))
);

CREATE TABLE notificacoes (
  id TEXT PRIMARY KEY,
  encomenda_id TEXT NOT NULL REFERENCES encomendas(id),
  canal TEXT NOT NULL DEFAULT 'whatsapp',
  destino TEXT NOT NULL,
  status TEXT NOT NULL DEFAULT 'pendente', -- pendente | enviada | falha
  enviada_em TEXT
);

CREATE INDEX idx_unidades_condominio ON unidades(condominio_id);
CREATE INDEX idx_moradores_unidade ON moradores(unidade_id, status);
CREATE INDEX idx_encomendas_unidade ON encomendas(unidade_id, status);
CREATE INDEX idx_encomendas_condominio ON encomendas(condominio_id, depositada_em);
CREATE INDEX idx_eventos_caixa ON eventos_caixa(caixa_id, criado_em);
