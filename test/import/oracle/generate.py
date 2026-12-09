#!/usr/bin/env python3
"""Deterministic Brain 2 instance generator covering all 67 event types.

Drives Brain 2's own writer (`Brain.record`) using only the canonical fictional
bakery cast (Forno & Farinha) plus impersonal synthetic slugs.

Usage:
    python3 -I test/import/oracle/generate.py --seed 1 --events 120 --out /tmp/inst [--brain2 PATH] [--now ISO]
"""
from __future__ import annotations

import argparse
import hashlib
import json
import os
import random
import shutil
import sys
from collections import Counter
from datetime import date, timedelta
from pathlib import Path

DEFAULT_NOW = "2026-12-01T12:00:00-03:00"


def _resolve_brain2(explicit: str | None) -> Path:
    candidates = []
    if explicit:
        candidates.append(Path(explicit))
    env_dir = os.environ.get("BRAIN2_DIR")
    if env_dir:
        candidates.append(Path(env_dir))
    candidates.append(Path.home() / "Github" / "oss" / "brain2")
    for cand in candidates:
        if (cand / "brainlib" / "core.py").is_file():
            return cand.resolve()
    raise SystemExit("Brain 2 checkout not found; pass --brain2 PATH or set BRAIN2_DIR")


def _sha(text: str) -> str:
    return hashlib.sha256(text.encode("utf-8")).hexdigest()[:16]


def generate_instance(seed: int, target_events: int, out_dir: Path, brain2_dir: Path,
                      now_iso: str = DEFAULT_NOW) -> dict:
    os.environ["BRAIN_NOW"] = now_iso
    brain2_str = str(brain2_dir)
    if brain2_str not in sys.path:
        sys.path.insert(0, brain2_str)

    from brainlib import config, core, schema, util

    rng = random.Random(seed)
    out_dir = out_dir.resolve()
    if out_dir.exists():
        shutil.rmtree(out_dir)

    (out_dir / "config").mkdir(parents=True, exist_ok=True)
    for rel in ("PLANNING", "PROFILE", "RAW/inbox", "FRESH", "reports", "PROCESSED/_ledger"):
        (out_dir / "vault" / rel).mkdir(parents=True, exist_ok=True)

    today = util.today()
    d = lambda offset: (today + timedelta(days=offset)).isoformat()  # noqa: E731

    # Mix legacy IDs (G1, P1, P1.1) and current IDs (GOAL-2, PROJ-2) in PLANNING/goals.md
    # so Brain 2's parser normalizes both formats.
    goals_md = (
        "# PLANNING — goals, projetos, entregáveis (Forno & Farinha — seed " + str(seed) + ")\n\n"
        "## G1 — Expansão da Forno & Farinha (seed " + str(seed) + ")\n"
        "- status: ativo\n"
        f"- horizonte: {d(60)}\n"
        "- por quê: ampliar capacidade do forno artesanal\n\n"
        "### P1 — Reforma do ponto da galeria\n"
        "- status: ativo\n"
        "- dono: voce\n"
        f"- [x] P1.1 Planta aprovada · prazo: {d(-10)} · feito: {d(-10)} · peso: 2\n"
        f"- [ ] P1.2 Obra hidráulica e exaustão · prazo: {d(18)} · peso: 3\n"
        "- [-] P1.3 Mezanino da esquina · cancelado\n\n"
        "## GOAL-2 — Operação estável do primeiro ponto\n"
        "- status: ativo\n"
        f"- horizonte: {d(90)}\n"
        "- por quê: manter qualidade da fornada diária\n\n"
        "### PROJ-2 — Manual e rotinas de produção\n"
        "- status: ativo\n"
        "- dono: heitor-demo\n"
        f"- [ ] PROJ-2.1 Caderno de fermentação · prazo: {d(-2)} · peso: 2\n"
        f"- [ ] PROJ-2.2 Treinamento da equipe · prazo: {d(25)} · peso: 3\n"
        "<!-- removidos: GOAL-9 · PROJ-9 -->\n"
    )

    (out_dir / "config" / "brain.toml").write_text(
        '[owner]\nid = "voce"\nname = "Você (demo)"\n\n'
        '[outbound]\nallow = ["caio-demo", "sonia-demo"]\n\n'
        '[publish]\ndestinations = ["slack:#padaria-socios"]\n',
        encoding="utf-8",
    )
    (out_dir / "vault" / "PLANNING" / "goals.md").write_text(goals_md, encoding="utf-8")
    (out_dir / "vault" / "PLANNING" / "log.md").write_text(
        f"# Log de mudanças em PLANNING\n\n{d(-20)} · seed {seed} · aprovado: \"ok\"\n",
        encoding="utf-8",
    )
    (out_dir / "vault" / "PROFILE" / "profile.md").write_text(
        "# PROFILE (demo)\n\nSócio-padeiro da Forno & Farinha (instância sintética).\n",
        encoding="utf-8",
    )

    inst = config.load(out_dir)
    b = core.Brain(inst)

    # Create raw + processed artifacts on disk
    def write_artifact_files(slug: str, day_offset: int, kind: str, title: str, body: str) -> tuple[str, str]:
        day = today + timedelta(days=day_offset)
        rel = f"PROCESSED/{day:%Y}/{day:%m}/{slug}.md"
        raw_rel = f"RAW/{day:%Y}/{day:%m}/{kind}/{slug}.md"
        p = inst.vault / rel
        rp = inst.vault / raw_rel
        p.parent.mkdir(parents=True, exist_ok=True)
        rp.parent.mkdir(parents=True, exist_ok=True)
        p.write_text(f"# {title}\n\n{body}\n", encoding="utf-8")
        rp.write_text(f"# RAW {title}\n\n{body}\n", encoding="utf-8")
        return rel, raw_rel

    art1_rel, art1_raw = write_artifact_files(
        f"ata-padaria-{seed}", -14, "reuniao",
        f"Ata de revisão da padaria (seed {seed})",
        "Discussão sobre forno, cardápio e fornecedores da Forno & Farinha.",
    )
    art2_rel, art2_raw = write_artifact_files(
        f"nota-producao-{seed}", -9, "nota",
        f"Nota de produção com acentuação e separadores (seed {seed})",
        "Anotações sobre fermentação natural e entregas da semana.",
    )

    owner = {"by": "owner"}
    agent = {"by": "agent", "prov": "observado", "source": art1_rel}
    system = {"by": "system"}

    # 1-3: People (added, updated, merged) using only canonical bakery cast + impersonal synthetic slug
    b.record([
        {"type": "person.added", "id": "voce", "date": d(-20), **owner,
         "data": {"name": "Você (demo)", "role": "Sócio-padeiro", "relation": "dono do cérebro", "demo": True}},
        {"type": "person.added", "id": "marina-demo", "date": d(-20), **owner,
         "data": {"name": "Marina-demo", "aliases": ["Mari-demo"], "role": "Sócia", "email": "marina-demo@example.com", "demo": True}},
        {"type": "person.added", "id": "heitor-demo", "date": d(-20), **owner,
         "data": {"name": "Heitor-demo", "role": "Padeiro-chefe", "email": "heitor-demo@example.com", "demo": True}},
        {"type": "person.added", "id": "sonia-demo", "date": d(-20), **owner,
         "data": {"name": "Sônia-demo", "role": "Contadora", "email": "sonia-demo@example.com", "demo": True}},
        {"type": "person.added", "id": "caio-demo", "date": d(-20), **owner,
         "data": {"name": "Caio-demo", "role": "Empreiteiro", "email": "caio-demo@example.com", "demo": True}},
        {"type": "person.added", "id": "contato-fornecedor-dup", "date": d(-19), **owner,
         "data": {"name": "Fornecedor Obra Dup", "role": "Duplicado", "demo": True}},
        {"type": "person.updated", "id": "marina-demo", "date": d(-18), **owner,
         "data": {"aliases_add": ["Chef Marina-demo"], "role": "Sócia e chef de confeitaria"}},
        {"type": "person.merged", "id": "contato-fornecedor-dup", "date": d(-17), **owner,
         "data": {"into": "caio-demo"}},
    ])

    # 13: artifact.added (with legacy project ref P1 normalized to PROJ-1)
    b.record([
        {"type": "artifact.added", "id": art1_rel, "date": d(-14), "by": "agent", "prov": "observado", "source": art1_raw,
         "data": {"kind": "reuniao", "title": f"Ata da obra (seed {seed})", "raw": art1_raw,
                   "people": ["voce", "marina-demo", "caio-demo"], "projects": ["P1"], "deliverable": "P1.2",
                   "summary": "Alinhamento da obra hidráulica e da exaustão do forno."}},
        {"type": "artifact.added", "id": art2_rel, "date": d(-9), "by": "agent", "prov": "observado", "source": art2_raw,
         "data": {"kind": "nota", "title": f"Nota produção (seed {seed})", "raw": art2_raw,
                   "people": ["heitor-demo"], "projects": ["PROJ-2"],
                   "summary": "Padrão de fermentação com acentuação: pão, açúcar, café."}},
    ])

    # Edge-case strings: unicode (accents, U+2028, U+2029, U+0085) and very long title (300+ chars)
    unicode_title = f"Conferir temperatura do forno turno manhã fermentaçãoaçúcar e café (seed {seed})"
    long_title = (
        f"[seed {seed}] Revisão completa do cronograma de abertura da padaria artesanal Forno & Farinha: "
        + "verificação de alvará sanitário, dutos de exaustão, estoque inicial de farinha orgânica, " * 3
        + "e escala da equipe de confeitaria."
    )

    # 4-8: Actions (opened, updated, closed, dropped, reopened), legacy refs (P1, P1.2, A-0001),
    # suggested dues, due confirmation, parked, blocked_by, duplicate merge, reopen cycle.
    b.record([
        {"type": "action.opened", "date": d(-13), **agent,
         "data": {"title": unicode_title, "owner": "voce", "due": d(-3), "due_suggested": True,
                   "due_reason": "prazo da ata de obra", "effort_min": 60, "project": "P1", "deliverable": "P1.2",
                   "people": ["caio-demo"]}},
        {"type": "action.opened", "date": d(-12), **agent,
         "data": {"title": long_title, "owner": "voce", "due": d(4), "due_suggested": True,
                   "due_reason": "sugestão antes da vistoria", "effort_min": 90, "project": "PROJ-2", "priority": "alta"}},
        {"type": "action.opened", "date": d(-11), **agent,
         "data": {"title": "Enviar orçamento revisado da galeria", "owner": "caio-demo", "list": "waiting",
                   "due": d(-1), "project": "PROJ-1", "unblocks": ["A-0002"]}},
        {"type": "action.opened", "date": d(-10), **owner,
         "data": {"title": "Revisar duplicata do cronograma da padaria", "owner": "voce", "project": "PROJ-2"}},
        {"type": "action.opened", "date": d(-10), **owner,
         "data": {"title": "Acompanhar norma municipal de exaustão", "owner": "voce", "list": "watching"}},
        {"type": "action.opened", "date": d(-9), **owner,
         "data": {"title": "Tarefa de ciclo fechar-reabrir", "owner": "voce", "due": d(5), "project": "PROJ-1"}},
    ])
    b.record([
        # Legacy ID A-0002 normalized to TASK-0002; confirm suggested due + set blocked_by
        {"type": "action.updated", "id": "A-0002", "date": d(-9), **owner,
         "data": {"due_confirmed": True, "blocked_by": ["TASK-0003"], "status": "fazendo",
                   "not_dup_add": ["TASK-0001"]}},
        # Park watching/later item
        {"type": "action.updated", "id": "TASK-0005", "date": d(-8), **owner,
         "data": {"parked": True}},
        # Duplicate merge via action.dropped
        {"type": "action.dropped", "id": "TASK-0004", "date": d(-8), **owner,
         "data": {"reason": "unificada como duplicata", "duplicate_of": "TASK-0002"}},
        # Reopen cycle: close -> reopen -> update
        {"type": "action.closed", "id": "TASK-0006", "date": d(-7), **agent,
         "data": {"how": "primeira entrega concluída", "outcome": "validado no balcão"}},
        {"type": "action.reopened", "id": "TASK-0006", "date": d(-6), **owner,
         "data": {"reason": "faltou conferência da contabilidade"}},
    ])

    # 9-10: Decisions + supersede chain
    b.record([
        {"type": "decision.made", "date": d(-12), **agent,
         "data": {"title": "Forno elétrico provisório", "decided_by": ["voce", "marina-demo"], "project": "P1"}},
        {"type": "decision.made", "date": d(-8), **agent,
         "data": {"title": "Forno a lenha definitivo na galeria", "decided_by": ["voce", "marina-demo"],
                   "project": "PROJ-1", "rationale": "assinatura da casa", "supersedes": "DEC-0001"}},
        {"type": "decision.superseded", "id": "DEC-0001", "date": d(-8), **agent,
         "data": {"by": "DEC-0002", "reason": "substituída pela decisão da galeria"}},
    ])

    # 11-12: Delivery + deliverable.updated
    b.record([
        {"type": "delivery.recorded", "date": d(-6), **owner,
         "data": {"title": "Planta da galeria aprovada", "ref": "P1.1", "result": "aprovada sem ressalvas",
                   "impact": "libera início da reforma"}},
        {"type": "deliverable.updated", "id": "PROJ-1.2", "date": d(-5), **agent,
         "data": {"status": "em-andamento", "evidence": art1_rel}},
    ])

    # 14-17: Proposals (opened, accepted, rejected, superseded)
    b.record([
        {"type": "proposal.opened", "date": d(-6), **agent,
         "data": {"kind": "fechar-acao", "target": "TASK-0006", "summary": "Fechar conferência da contabilidade"}},
        {"type": "proposal.opened", "date": d(-6), **agent,
         "data": {"kind": "reestimar", "target": "TASK-0001", "summary": "Ajustar esforço do forno para 90m"}},
        {"type": "proposal.opened", "date": d(-6), **agent,
         "data": {"kind": "framework", "summary": "Sugerir melhoria na agenda do Brain",
                   "issue_title": "Melhorar aviso de prazo na agenda",
                   "issue_body": "Exemplo fictício da padaria Forno & Farinha."}},
    ])
    b.record([
        {"type": "proposal.accepted", "id": "PROP-0003", "date": d(-5), **owner,
         "data": {"quote": "ok, pode virar sugestão"}},
        {"type": "proposal.rejected", "id": "PROP-0002", "date": d(-5), **owner,
         "data": {"quote": "mantém 60 minutos"}},
        {"type": "proposal.superseded", "id": "PROP-0001", "date": d(-5), **system,
         "data": {"reason": "resolvida diretamente no fluxo", "outcome": "aceita"}},
    ])

    # 18-20: progress.declared, plan.changed, onboarding.finished
    b.record([
        {"type": "progress.declared", "id": "G1", "date": d(-4), **owner,
         "data": {"pct": 45, "note": "obra em andamento"}},
        {"type": "plan.changed", "date": d(-4), **owner,
         "data": {"diff": "+ PROJ-2.2 Treinamento da equipe", "reason": "incluir treino no plano", "approval": "ok"}},
        {"type": "onboarding.finished", "date": d(-19), **owner, "data": {}},
    ])

    # 21-25: Messages (drafted, approved, sent, failed, cancelled)
    msg1_text = "Oi Caio-demo, tudo certo para a vistoria de amanhã?"
    msg2_text = "Oi Sônia-demo, segue resumo do fechamento."
    msg3_text = "Rascunho cancelado de teste."
    b.record([
        {"type": "message.drafted", "date": d(-4), **owner, "data": {"to": "caio-demo", "text": msg1_text}},
        {"type": "message.drafted", "date": d(-4), **owner, "data": {"to": "sonia-demo", "text": msg2_text}},
        {"type": "message.drafted", "date": d(-4), **owner, "data": {"to": "marina-demo", "text": msg3_text}},
    ])
    b.record([
        {"type": "message.approved", "id": "MSG-0001", "date": d(-4), **owner,
         "data": {"quote": "pode mandar", "text_sha": _sha(msg1_text)}},
        {"type": "message.sent", "id": "MSG-0001", "date": d(-4), **owner,
         "data": {"text_sha": _sha(msg1_text)}},
        {"type": "message.failed", "id": "MSG-0002", "date": d(-4), **system,
         "data": {"error": "canal temporariamente indisponível"}},
        {"type": "message.cancelled", "id": "MSG-0003", "date": d(-4), **owner, "data": {}},
    ])

    # 26-29: Shares (requested, approved, published, cancelled)
    b.record([
        {"type": "share.requested", "date": d(-4), **owner,
         "data": {"report": "reports/semanal.md", "destination": "slack:#padaria-socios", "content_sha": _sha("r1")}},
        {"type": "share.requested", "date": d(-4), **owner,
         "data": {"report": "reports/rascunho.md", "destination": "slack:#padaria-socios", "content_sha": _sha("r2")}},
    ])
    b.record([
        {"type": "share.approved", "id": "PUB-0001", "date": d(-4), **owner,
         "data": {"quote": "publicar semanal", "content_sha": _sha("r1")}},
        {"type": "share.published", "id": "PUB-0001", "date": d(-4), **owner, "data": {}},
        {"type": "share.cancelled", "id": "PUB-0002", "date": d(-4), **owner, "data": {}},
    ])

    # 30-33: Focus (planned, approved, applied, removed)
    focus_sha = _sha(f"focus-plan-{seed}")
    b.record([
        {"type": "focus.planned", "date": d(-3), **system,
         "data": {"plan_file": "FRESH/focus.md", "sha": focus_sha,
                   "blocks": [{"action": "TASK-0002", "start": f"{d(1)}T09:00:00-03:00", "end": f"{d(1)}T10:30:00-03:00"}]}},
    ])
    b.record([
        {"type": "focus.approved", "id": "FOCUS-0001", "date": d(-3), **owner,
         "data": {"quote": "aprovo blocos", "sha": focus_sha}},
        {"type": "focus.applied", "id": "FOCUS-0001", "date": d(-3), **owner,
         "data": {"mode": "ics", "created": [{"action": "TASK-0002", "event_id": "ics-1"}]}},
        {"type": "focus.removed", "id": "FOCUS-0001", "date": d(-2), **owner,
         "data": {"removed": [{"action": "TASK-0002", "event_id": "ics-1"}]}},
    ])

    # 34-37: Connectors + Run
    b.record([
        {"type": "connector.pulled", "id": "slack:padaria", "date": d(-3), **system, "data": {"changed": True}},
        {"type": "connector.failed", "id": "gmail:padaria", "date": d(-3), **system, "data": {"error": "timeout"}},
        {"type": "connector.forgotten", "id": "gmail:padaria", "date": d(-2), **owner, "data": {}},
        {"type": "run.completed", "id": f"run-{seed}-1", "date": d(-2), **system, "data": {"ok": True}},
    ])

    # 38-41: Questions (asked, answered, applied, dropped)
    b.record([
        {"type": "question.asked", "date": d(-3), **agent,
         "data": {"kind": "classificacao", "text": "Qual projeto recebe a compra da balança?",
                   "options": ["PROJ-1", "PROJ-2"], "context": ["TASK-0001"]}},
        {"type": "question.asked", "date": d(-3), **agent,
         "data": {"kind": "confirmacao", "text": "Manter revisão de fornecedor aberta?",
                   "options": ["Sim", "Não"], "context": ["TASK-0003"]}},
        {"type": "question.asked", "date": d(-2), **agent,
         "data": {"kind": "identidade", "text": "Confirmar papel de Sônia-demo na reforma?",
                   "options": ["Revisora", "Consultora"], "context": ["sonia-demo"]}},
    ])
    b.record([
        {"type": "question.answered", "id": "ASK-0001", "date": d(-2), **owner,
         "data": {"answer": "PROJ-1"}},
        {"type": "question.applied", "id": "ASK-0001", "date": d(-2), **agent,
         "data": {"how": "vinculado ao PROJ-1"}},
        {"type": "question.dropped", "id": "ASK-0002", "date": d(-2), **owner,
         "data": {"reason": "já esclarecido na reunião"}},
    ])

    # 42-49: Feedback (added, revised, approved, pushed, synced, failed, withdrawn, retracted)
    fb1_sha = _sha("fb1-text")
    b.record([
        {"type": "feedback.added", "date": d(-3), **agent,
         "data": {"kind": "sugestao", "title": "Aviso de atraso na tela inicial", "body": "Exemplo da padaria", "proposal": "PROP-0003"}},
        {"type": "feedback.added", "date": d(-3), **owner,
         "data": {"kind": "bug", "title": "Erro no filtro de tarefas", "body": "Passos no demo"}},
    ])
    issue_num = 900 + seed
    issue_url = f"https://github.com/BVLCQ/second-brain-framework/issues/{issue_num}"
    b.record([
        {"type": "feedback.revised", "id": "FB-0001", "date": d(-2), **owner,
         "data": {"title": "Aviso claro de atraso na tela inicial"}},
        {"type": "feedback.failed", "id": "FB-0001", "date": d(-2), **system,
         "data": {"error": "falha temporária de rede"}},
        {"type": "feedback.approved", "id": "FB-0001", "date": d(-2), **owner,
         "data": {"quote": "pode publicar", "text_sha": fb1_sha}},
        {"type": "feedback.pushed", "id": "FB-0001", "date": d(-2), **owner,
         "data": {"number": issue_num, "url": issue_url}},
        {"type": "feedback.synced", "id": "FB-0001", "date": d(-1), **system,
         "data": {"state": "open"}},
        {"type": "feedback.retracted", "id": "FB-0001", "date": d(-1), **owner,
         "data": {"mode": "correct", "reason": "escopo corrigido", "number": issue_num, "url": issue_url}},
        {"type": "feedback.withdrawn", "id": "FB-0002", "date": d(-2), **owner,
         "data": {"reason": "já resolvido em outra versão"}},
    ])

    # 50: ids.migrated
    b.record([
        {"type": "ids.migrated", "date": d(-15), **system,
         "data": {"map": {"A-0001": "TASK-0001", "G1": "GOAL-1"}, "backup_sha": _sha(f"bak-{seed}")}},
    ])

    # 51-65: Portfolio (areas, processes, opportunities including lateral stages + promotion, doc links)
    b.record([
        {"type": "area.added", "id": "producao", "date": d(-12), **owner, "data": {"name": "Produção", "aliases": ["Cozinha"]}},
        {"type": "area.added", "id": "atendimento", "date": d(-12), **owner, "data": {"name": "Atendimento"}},
        {"type": "area.updated", "id": "atendimento", "date": d(-11), **owner, "data": {"aliases_add": ["Balcão"]}},
        {"type": "process.added", "date": d(-11), **owner,
         "data": {"title": "Fornada da manhã", "area": "producao", "owner": "heitor-demo",
                   "executors": ["heitor-demo", "voce"], "recurrence": "diaria", "duration_min": 180, "maturity": 4}},
        {"type": "process.added", "date": d(-11), **owner,
         "data": {"title": "Planilha antiga de encomendas", "area": "atendimento", "owner": "marina-demo",
                   "recurrence": "sob-demanda", "per_month": 12, "duration_min": 30, "maturity": 2}},
        {"type": "process.updated", "id": "PROC-0001", "date": d(-10), **owner,
         "data": {"tools": ["forno a lenha", "balança"]}},
        {"type": "process.retired", "id": "PROC-0002", "date": d(-9), **owner,
         "data": {"reason": "substituída pelo controle digital"}},
    ])
    b.record([
        {"type": "opportunity.added", "date": d(-9), **owner,
         "data": {"title": "Controle de rendimento da fornada", "area": "producao", "process": "PROC-0001",
                   "goal": "GOAL-2", "hours_saved": 4.5, "kind": "melhoria-de-processo"}},
        {"type": "opportunity.added", "date": d(-8), **agent,
         "data": {"title": "Reservas online do balcão", "area": "atendimento", "kind": "novo-processo"}},
        {"type": "opportunity.added", "date": d(-8), **owner,
         "data": {"title": "Compra de forno industrial secundário", "area": "producao", "kind": "estruturante"}},
    ])
    b.record([
        {"type": "opportunity.updated", "id": "OPP-0001", "date": d(-7), **owner,
         "data": {"gain": "menos desperdício de massa"}},
        {"type": "opportunity.scored", "id": "OPP-0001", "date": d(-7), **owner,
         "data": {"impact": 4, "confidence": 4, "ease": 3}},
        {"type": "opportunity.scored", "id": "OPP-0002", "date": d(-7), **agent,
         "data": {"impact": 3, "confidence": 4, "ease": 4, "ice_suggested": True, "reason": "estimativa inicial"}},
        {"type": "opportunity.evidence", "id": "OPP-0001", "date": d(-6), **agent,
         "data": {"source": art2_rel}},
        {"type": "opportunity.promoted", "id": "OPP-0001", "date": d(-5), **owner,
         "data": {"goal": "GOAL-2", "project": "PROJ-2", "deliverable": "PROJ-2.1"}},
        {"type": "opportunity.status", "id": "OPP-0001", "date": d(-4), **owner,
         "data": {"status": "em-andamento"}},
        # Lateral opportunity stages (both require reason)
        {"type": "opportunity.status", "id": "OPP-0002", "date": d(-4), **owner,
         "data": {"status": "em-espera", "reason": "aguardando abertura da galeria"}},
        {"type": "opportunity.status", "id": "OPP-0003", "date": d(-4), **owner,
         "data": {"status": "descartada", "reason": "investimento fora do orçamento atual"}},
        # Doc links: linked -> suggested -> synced -> unlinked
        {"type": "doc.linked", "id": "OPP-0001", "date": d(-4), **owner,
         "data": {"target": "OPP-0001", "kind": "one-pager", "ref": "https://example.com/docs/opp-0001", "title": "One-pager fornada"}},
        {"type": "doc.suggested", "id": "OPP-0001", "date": d(-3), **agent,
         "data": {"target": "OPP-0001", "ref": "https://example.com/docs/opp-0001", "what": "atualizar métricas de perda"}},
        {"type": "doc.synced", "id": "OPP-0001", "date": d(-2), **system,
         "data": {"target": "OPP-0001", "ref": "https://example.com/docs/opp-0001", "fields": {"status": "em-andamento"}}},
        {"type": "doc.unlinked", "id": "OPP-0001", "date": d(-1), **owner,
         "data": {"target": "OPP-0001", "ref": "https://example.com/docs/opp-0001"}},
    ])
    # 66-67 (Brain 2.67.0): closing in Drive, approved per item by the owner. Dropped: the folder goes to the trash.
    # Delivered: folder renamed with "[Done] ". A one-pager stays linked with a suggestion, so dumps carry one.
    b.record([
        {"type": "doc.linked", "id": "OPP-0002", "date": d(-3), **owner,
         "data": {"target": "OPP-0002", "kind": "one-pager", "ref": "https://example.com/docs/opp-0002",
                  "title": "One-pager — OPP-0002: Reservas online do balcão"}},
        {"type": "doc.suggested", "id": "OPP-0002", "date": d(-2), **agent,
         "data": {"target": "OPP-0002", "ref": "https://example.com/docs/opp-0002", "what": "incluir horário de pico"}},
        {"type": "opportunity.status", "id": "OPP-0001", "date": d(-2), **owner, "data": {"status": "entregue"}},
        {"type": "doc.linked", "id": "OPP-0001", "date": d(-2), **owner,
         "data": {"target": "OPP-0001", "kind": "pasta", "ref": "https://example.com/drive/opp-0001",
                  "title": "OPP-0001: Controle de rendimento da fornada"}},
        {"type": "doc.close_approved", "id": "OPP-0001", "date": d(-1), **owner,
         "data": {"target": "OPP-0001", "ref": "https://example.com/drive/opp-0001", "action": "rename"}},
        {"type": "doc.closed", "id": "OPP-0001", "date": d(0), **agent,
         "data": {"target": "OPP-0001", "ref": "https://example.com/drive/opp-0001", "action": "rename",
                  "name": "[Done] OPP-0001: Controle de rendimento da fornada"}},
    ])
    b.record([
        {"type": "doc.linked", "id": "OPP-0003", "date": d(-3), **owner,
         "data": {"target": "OPP-0003", "kind": "pasta", "ref": "https://example.com/drive/opp-0003",
                  "title": "OPP-0003: Compra de forno industrial secundário"}},
        {"type": "doc.close_approved", "id": "OPP-0003", "date": d(-1), **owner,
         "data": {"target": "OPP-0003", "ref": "https://example.com/drive/opp-0003", "action": "trash"}},
        {"type": "doc.closed", "id": "OPP-0003", "date": d(0), **agent,
         "data": {"target": "OPP-0003", "ref": "https://example.com/drive/opp-0003", "action": "trash"}},
    ])

    # Seed-driven additional events up to target_events
    people_pool = ["voce", "marina-demo", "heitor-demo", "sonia-demo", "caio-demo"]
    projects_pool = ["PROJ-1", "PROJ-2"]
    priorities = ["alta", "normal", "baixa"]
    step_idx = 0
    while len(b.read_events()) < target_events:
        step_idx += 1
        kind = rng.choice(["task", "decision", "win", "opp_score"])
        day_off = rng.randint(-12, 0)
        if kind == "task":
            who = rng.choice(people_pool)
            lst = "mine" if who == "voce" else "waiting"
            due_off = rng.randint(-5, 14)
            suggested = (step_idx % 2 == 0)
            data = {
                "title": f"Rotina {seed}-{step_idx}: revisão de lote {rng.randint(10, 99)}",
                "owner": who,
                "list": lst,
                "due": d(due_off),
                "effort_min": rng.choice([30, 45, 60, 90]),
                "priority": rng.choice(priorities),
                "project": rng.choice(projects_pool),
            }
            if suggested:
                data["due_suggested"] = True
                data["due_reason"] = f"estimativa seed {seed}"
                ev = {"type": "action.opened", "date": d(day_off), **agent, "data": data}
            else:
                ev = {"type": "action.opened", "date": d(day_off), **owner, "data": data}
            b.record_one(ev)
        elif kind == "decision":
            b.record_one({
                "type": "decision.made",
                "date": d(day_off),
                **owner,
                "data": {
                    "title": f"Ajuste operacional {seed}-{step_idx}",
                    "decided_by": ["voce", rng.choice(people_pool[1:])],
                    "project": rng.choice(projects_pool),
                },
            })
        elif kind == "win":
            b.record_one({
                "type": "delivery.recorded",
                "date": d(day_off),
                **owner,
                "data": {
                    "title": f"Entrega semanal {seed}-{step_idx}",
                    "ref": rng.choice(projects_pool),
                    "result": f"{rng.randint(2, 9)} itens conferidos",
                },
            })
        else:
            b.record_one({
                "type": "opportunity.scored",
                "id": "OPP-0001",
                "date": d(day_off),
                **owner,
                "data": {
                    "impact": rng.randint(2, 5),
                    "confidence": rng.randint(2, 5),
                    "ease": rng.randint(2, 5),
                },
            })

    problems = b.validate_all()
    if problems:
        raise RuntimeError(f"Generated instance failed validation ({len(problems)}): {problems[:5]}")

    counts = Counter(ev["type"] for ev in b.read_events())
    missing = sorted(set(schema.TYPES.keys()) - set(counts.keys()))
    if missing:
        raise RuntimeError(f"Generator missed {len(missing)} event type(s): {missing}")

    return {
        "seed": seed,
        "out_dir": str(out_dir),
        "total_events": sum(counts.values()),
        "distinct_event_types": len(counts),
    }


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate deterministic Brain 2 instance covering all 67 event types.")
    parser.add_argument("--seed", type=int, required=True)
    parser.add_argument("--events", type=int, default=110)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--brain2", type=str, default=None)
    parser.add_argument("--now", type=str, default=DEFAULT_NOW)
    args = parser.parse_args(argv)

    brain2_dir = _resolve_brain2(args.brain2)
    summary = generate_instance(args.seed, args.events, args.out, brain2_dir, now_iso=args.now)
    print(json.dumps(summary, sort_keys=True))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
