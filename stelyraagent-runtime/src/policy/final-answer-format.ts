import type { StructuredFinalAnswer } from './output-validator.ts';
import { normalizeOutputLanguage } from './output-language.ts';

/**
 * The model's structured fields are the contract; this renderer makes sure the
 * user-facing answer remains readable even when the model puts all useful
 * detail in those fields and leaves output.answer as one plain paragraph.
 */
export function formatStructuredFinalAnswer(
  value: StructuredFinalAnswer,
  language = 'en',
  maxCharacters = 12_000,
  title?: string | null,
): string {
  const copy = labels(normalizeOutputLanguage(language));
  const sections: string[] = [
    ...(title?.trim() ? [`# ${title.trim()}`] : []),
    `## ${copy.summary}`,
    value.answer.trim(),
  ];

  if (value.keyFactors.length > 0) {
    sections.push(`## ${copy.keyFactors}`);
    sections.push(value.keyFactors.map((factor) => {
      const summary = factor.summary?.trim();
      return `- **${factor.title.trim()}**${summary ? ` — ${summary}` : ''}`;
    }).join('\n'));
  }

  if (value.timingWindows.length > 0) {
    sections.push(`## ${copy.timing}`);
    sections.push(value.timingWindows.map((window) => {
      const title = window.title?.trim() || copy.window;
      const dates = [window.start?.trim(), window.end?.trim()].filter(Boolean).join(' – ');
      const summary = window.summary?.trim();
      return `- **${title}**${dates ? ` (${dates})` : ''}${summary ? ` — ${summary}` : ''}`;
    }).join('\n'));
  }

  if (value.limitations.length > 0) {
    sections.push(`## ${copy.limitations}`);
    sections.push(value.limitations.map((item) => `- ${item.trim()}`).join('\n'));
  }

  if (value.followUps.length > 0) {
    sections.push(`## ${copy.followUps}`);
    sections.push(value.followUps.map((item) => `- ${item.trim()}`).join('\n'));
  }

  const rendered = sections.filter((section) => section.trim().length > 0).join('\n\n');
  if (rendered.length <= maxCharacters) return rendered;
  const clipped = rendered.slice(0, Math.max(1, maxCharacters - 1));
  const boundary = clipped.lastIndexOf('\n');
  const safe = boundary >= Math.floor(maxCharacters * 0.7) ? clipped.slice(0, boundary) : clipped;
  return `${safe.trimEnd()}…`;
}

function labels(language: string): {
  summary: string;
  keyFactors: string;
  timing: string;
  window: string;
  limitations: string;
  followUps: string;
} {
  if (language === 'zh-Hans') {
    return { summary: '结论', keyFactors: '关键因素', timing: '时间窗口', window: '窗口', limitations: '说明与限制', followUps: '后续可以继续' };
  }
  if (language === 'es') {
    return { summary: 'Resumen', keyFactors: 'Factores clave', timing: 'Ventanas de tiempo', window: 'Ventana', limitations: 'Límites', followUps: 'Siguientes pasos' };
  }
  if (language === 'fr') {
    return { summary: 'Résumé', keyFactors: 'Facteurs clés', timing: 'Fenêtres temporelles', window: 'Fenêtre', limitations: 'Limites', followUps: 'Pour aller plus loin' };
  }
  if (language === 'de') {
    return { summary: 'Zusammenfassung', keyFactors: 'Schlüsselfaktoren', timing: 'Zeitfenster', window: 'Fenster', limitations: 'Hinweise und Grenzen', followUps: 'Nächste Schritte' };
  }
  if (language === 'it') {
    return { summary: 'Sintesi', keyFactors: 'Fattori chiave', timing: 'Finestre temporali', window: 'Finestra', limitations: 'Limiti', followUps: 'Passi successivi' };
  }
  if (language === 'pt-BR') {
    return { summary: 'Resumo', keyFactors: 'Fatores principais', timing: 'Janelas de tempo', window: 'Janela', limitations: 'Limites', followUps: 'Próximos passos' };
  }
  if (language === 'ko') {
    return { summary: '요약', keyFactors: '핵심 요인', timing: '시간 창', window: '창', limitations: '한계와 참고사항', followUps: '다음 단계' };
  }
  if (language === 'tr') {
    return { summary: 'Özet', keyFactors: 'Temel faktörler', timing: 'Zaman aralıkları', window: 'Aralık', limitations: 'Sınırlar', followUps: 'Sonraki adımlar' };
  }
  return { summary: 'Conclusion', keyFactors: 'Key factors', timing: 'Timing windows', window: 'Window', limitations: 'Limitations', followUps: 'Follow-up' };
}
