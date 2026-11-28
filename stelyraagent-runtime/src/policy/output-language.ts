export const OUTPUT_LANGUAGE_CODES = [
  'auto',
  'en',
  'zh-Hans',
  'es',
  'fr',
  'tr',
  'de',
  'it',
  'pt-BR',
  'ko',
] as const;

export type OutputLanguage = (typeof OUTPUT_LANGUAGE_CODES)[number];

export function normalizeOutputLanguage(_value: unknown): OutputLanguage {
  // The product currently delivers all agent-visible text in English, even
  // for older in-flight runs that stored another requested language.
  return 'en';
}

type AgentCopyKey =
  | 'planReviewLead'
  | 'advancedPlanReview'
  | 'resolutionPrompt'
  | 'requiredProfilePrompt'
  | 'missingInformationPrompt'
  | 'primaryProfileLabel'
  | 'secondaryProfileLabel'
  | 'analysisLocationLabel'
  | 'analysisDateLabel'
  | 'analysisPeriodLabel'
  | 'chooseLocationPrompt'
  | 'chooseDatePrompt'
  | 'choosePeriodPrompt'
  | 'completePrimaryProfilePrompt'
  | 'completeSecondaryProfilePrompt'
  | 'astrologyIntentPrompt'
  | 'safeFallbackPrompt'
  | 'budgetFallbackPrompt';

const COPY: Record<AgentCopyKey, Partial<Record<OutputLanguage, string>>> = {
  planReviewLead: {
    en: 'Review this analysis plan before local calculation.',
    'zh-Hans': '在本地计算前，请确认这份分析计划。',
  },
  advancedPlanReview: {
    en: 'This analysis includes an advanced or conditional chart and needs your confirmation.',
    'zh-Hans': '这次分析包含高级或条件星盘，需要你的确认。',
  },
  resolutionPrompt: {
    en: 'How precise should the timing search be?',
    'zh-Hans': '时间范围的搜索精度要多高？',
  },
  requiredProfilePrompt: {
    en: 'Select an existing profile or add the other person required for this relationship analysis.',
    'zh-Hans': '请选择已有档案，或添加这次关系分析所需的另一位对象。',
  },
  missingInformationPrompt: {
    en: 'Complete the missing information before continuing this local calculation.',
    'zh-Hans': '请补充缺少的信息，然后继续本地计算。',
  },
  primaryProfileLabel: {
    en: 'Your profile',
    'zh-Hans': '你的档案',
  },
  secondaryProfileLabel: {
    en: 'Other person',
    'zh-Hans': '另一位对象',
  },
  analysisLocationLabel: {
    en: 'Analysis location',
    'zh-Hans': '分析地点',
  },
  analysisDateLabel: {
    en: 'Analysis date',
    'zh-Hans': '分析日期',
  },
  analysisPeriodLabel: {
    en: 'Analysis period',
    'zh-Hans': '分析时段',
  },
  chooseLocationPrompt: {
    en: 'Choose the structured location needed for this calculation.',
    'zh-Hans': '请选择这次计算所需的地点。',
  },
  chooseDatePrompt: {
    en: 'Choose the date needed for this calculation.',
    'zh-Hans': '请选择这次计算所需的日期。',
  },
  choosePeriodPrompt: {
    en: 'Choose the time period needed for this calculation.',
    'zh-Hans': '请选择这次计算所需的时间范围。',
  },
  completePrimaryProfilePrompt: {
    en: 'Complete your profile before running this chart.',
    'zh-Hans': '请先完善你的档案，再运行这张盘。',
  },
  completeSecondaryProfilePrompt: {
    en: 'Select an existing profile or add the other person required for this chart.',
    'zh-Hans': '请选择已有档案，或添加这张盘所需的另一位对象。',
  },
  astrologyIntentPrompt: {
    en: 'I can help with astrology analysis. Please send an astrology-related question, such as what you want to understand and the time period or person involved.',
    'zh-Hans': '我可以帮你做占星分析。请发送与占星相关的问题，例如你想了解的主题，以及涉及的时间范围或对象。',
    es: 'Puedo ayudarte con un análisis astrológico. Envía una pregunta relacionada con la astrología, por ejemplo qué quieres comprender y el periodo o la persona implicada.',
    fr: "Je peux vous aider avec une analyse astrologique. Envoyez une question liée à l'astrologie, par exemple ce que vous souhaitez comprendre et la période ou la personne concernée.",
    tr: 'Astroloji analizi konusunda yardımcı olabilirim. Lütfen neyi anlamak istediğinizi ve ilgili dönem ya da kişiyi belirten astrolojiyle ilgili bir soru gönderin.',
    de: 'Ich kann dir bei einer astrologischen Analyse helfen. Sende bitte eine astrologische Frage, zum Beispiel, was du verstehen möchtest und um welchen Zeitraum oder welche Person es geht.',
    it: "Posso aiutarti con un'analisi astrologica. Invia una domanda sull'astrologia, ad esempio cosa vuoi comprendere e quale periodo o persona riguarda.",
    'pt-BR': 'Posso ajudar com uma análise astrológica. Envie uma pergunta relacionada à astrologia, como o que você quer entender e qual período ou pessoa está envolvido.',
    ko: '점성술 분석을 도와드릴 수 있어요. 무엇을 이해하고 싶은지, 관련된 기간이나 사람을 포함한 점성술 질문을 보내 주세요.',
  },
  safeFallbackPrompt: {
    en: 'This analysis could not produce a verifiable result. No Credit was charged. Please retry or narrow the question.',
    'zh-Hans': '本次分析未能生成可验证的结果，未扣除积分。请重试或缩小问题范围。',
    es: 'Este análisis no pudo generar un resultado verificable. No se ha cobrado el crédito. Inténtalo de nuevo o acota la pregunta.',
    fr: "Cette analyse n'a pas produit de résultat vérifiable. Aucun crédit n'a été débité. Réessayez ou précisez la question.",
    tr: 'Bu analiz doğrulanabilir bir sonuç üretemedi. Kredi harcanmadı. Lütfen tekrar deneyin veya soruyu daraltın.',
    de: 'Diese Analyse konnte kein überprüfbares Ergebnis erzeugen. Es wurde kein Credit belastet. Versuche es erneut oder grenze die Frage ein.',
    it: "Questa analisi non ha prodotto un risultato verificabile. Il credito non è stato addebitato. Riprova o restringi la domanda.",
    'pt-BR': 'Esta análise não conseguiu gerar um resultado verificável. Nenhum crédito foi cobrado. Tente novamente ou restrinja a pergunta.',
    ko: '이번 분석에서 검증 가능한 결과를 만들지 못했습니다. 크레딧이 차감되지 않았습니다. 다시 시도하거나 질문 범위를 좁혀 주세요.',
  },
  budgetFallbackPrompt: {
    en: 'This run reached its analysis budget before a verifiable final result could be completed. No Credit was charged.',
    'zh-Hans': '本次分析在生成可验证结果前已达到计算预算，未扣除积分。',
    es: 'Este análisis alcanzó su presupuesto antes de completar un resultado verificable. No se ha cobrado el crédito.',
    fr: "Cette analyse a atteint son budget avant de produire un résultat vérifiable. Aucun crédit n'a été débité.",
    tr: 'Bu çalışma doğrulanabilir bir sonuç tamamlanmadan analiz bütçesine ulaştı. Kredi harcanmadı.',
    de: 'Dieser Lauf hat sein Analysebudget erreicht, bevor ein überprüfbares Ergebnis fertiggestellt werden konnte. Es wurde kein Credit belastet.',
    it: "Questa esecuzione ha raggiunto il budget prima di completare un risultato verificabile. Il credito non è stato addebitato.",
    'pt-BR': 'Esta execução atingiu o orçamento de análise antes de concluir um resultado verificável. Nenhum crédito foi cobrado.',
    ko: '검증 가능한 최종 결과를 완료하기 전에 분석 예산에 도달했습니다. 크레딧이 차감되지 않았습니다.',
  },
};

export function localizedAgentCopy(key: AgentCopyKey, language: unknown): string {
  const normalized = normalizeOutputLanguage(language);
  return COPY[key][normalized] ?? COPY[key].en ?? key;
}

/**
 * Failure reasons are user-visible and must never expose provider/runtime error
 * text. The matching is intentionally coarse: it selects a safe presentation
 * bucket while keeping implementation details out of the financial response.
 */
export function localizedRunFailure(error: unknown, language: unknown): string {
  const normalized = normalizeOutputLanguage(language);
  const raw = error instanceof Error ? error.message : typeof error === 'string' ? error : '';
  const isGroundingFailure = /evidence|grounded|non.?billable|repeated|validate|budget|astrology calculation/i.test(raw);

  switch (normalized) {
    case 'zh-Hans':
      return isGroundingFailure
        ? '本次分析未能生成可验证的结果，积分已退回。请重试或缩小问题范围。'
        : '本次分析未能完成，积分已退回。请检查资料后重试。';
    case 'es':
      return isGroundingFailure
        ? 'Este análisis no pudo generar un resultado verificable. Se ha devuelto el crédito. Inténtalo de nuevo o acota la pregunta.'
        : 'El análisis no pudo completarse. Se ha devuelto el crédito. Revisa los datos e inténtalo de nuevo.';
    case 'fr':
      return isGroundingFailure
        ? "Cette analyse n'a pas produit de résultat vérifiable. Le crédit a été rendu. Réessayez ou précisez la question."
        : "L'analyse n'a pas pu être terminée. Le crédit a été rendu. Vérifiez les informations puis réessayez.";
    case 'de':
      return isGroundingFailure
        ? 'Diese Analyse konnte kein überprüfbares Ergebnis erzeugen. Der Credit wurde zurückerstattet. Versuche es erneut oder grenze die Frage ein.'
        : 'Die Analyse konnte nicht abgeschlossen werden. Der Credit wurde zurückerstattet. Prüfe die Angaben und versuche es erneut.';
    case 'it':
      return isGroundingFailure
        ? "Questa analisi non ha prodotto un risultato verificabile. Il credito è stato restituito. Riprova o restringi la domanda."
        : "L'analisi non è stata completata. Il credito è stato restituito. Controlla i dati e riprova.";
    case 'pt-BR':
      return isGroundingFailure
        ? 'Esta análise não conseguiu gerar um resultado verificável. O crédito foi devolvido. Tente novamente ou restrinja a pergunta.'
        : 'A análise não pôde ser concluída. O crédito foi devolvido. Verifique os dados e tente novamente.';
    case 'ko':
      return isGroundingFailure
        ? '이번 분석에서 검증 가능한 결과를 만들지 못했습니다. 크레딧이 반환되었습니다. 다시 시도하거나 질문 범위를 좁혀 주세요.'
        : '분석을 완료하지 못했습니다. 크레딧이 반환되었습니다. 정보를 확인한 후 다시 시도해 주세요.';
    case 'tr':
      return isGroundingFailure
        ? 'Bu analiz doğrulanabilir bir sonuç üretemedi. Kredi iade edildi. Lütfen tekrar deneyin veya soruyu daraltın.'
        : 'Analiz tamamlanamadı. Kredi iade edildi. Bilgileri kontrol edip tekrar deneyin.';
    case 'auto':
    case 'en':
      return isGroundingFailure
        ? 'This analysis could not produce a verifiable result. Your Credit was returned. Please retry or narrow the question.'
        : 'This analysis could not be completed. Your Credit was returned. Please check the information and retry.';
  }
}
