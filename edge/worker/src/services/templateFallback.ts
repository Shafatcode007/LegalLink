import type { CaseType, ChecklistItem, TriageResponseBody } from '../schemas/triage';
import { DISCLAIMER_TRIAGE, TEMPLATE_ITEMS } from '../schemas/triage';
import { TRIAGE_PROMPT_VERSION } from '../../prompts/triage_v1';

export interface TemplateFallbackInput {
  case_type: CaseType;
  answers: Record<string, unknown>;
}

const TEMPLATE_OVERVIEW: Record<CaseType, string> = {
  bail: 'আপনার মামলাটি জামিন সংক্রান্ত। গ্রেপ্তারের পর জামিনের আবেদন করতে হবে। আইনজীবীর পরামর্শ নিন।',
  criminal: 'আপনার মামলাটি ক্রিমিনাল সংক্রান্ত। এফআইআর দায়ের ও চার্জশিট প্রস্তুতির প্রয়োজন হতে পারে। আইনজীবীর পরামর্শ নিন।',
  family: 'আপনার মামলাটি পারিবারিক সংক্রান্ত। বিবাহনামা, তালাক নোটিস বা ভরণপোಷণ সম্পর্কিত দলিল প্রয়োজন হতে পারে। আইনজীবীর পরামর্শ নিন।',
  property: 'আপনার মামলাটি সম্পত্তি সংক্রান্ত। দলিল, খতিয়ান ও মালিকানার প্রমাণ প্রয়োজন হতে পারে। আইনজীবীর পরামর্শ নিন।',
  labor: 'আপনার মামলাটি শ্রম সংক্রান্ত। চাকরির চুক্তি, বেতন স্লিপ ও ছাড়পত্র প্রয়োজন হতে পারে। আইনজীবীর পরামর্শ নিন।',
  women_child: 'আপনার মামলাটি নারী ও শিশু সুরক্ষা সংক্রান্ত। মেডিকেল রিপোর্ট ও এফআইআর কপি প্রয়োজন হতে পারে। আইনজীবীর পরামর্শ নিন।',
};

const TEMPLATE_ACTIONS: Record<CaseType, string[]> = {
  bail: ['সংশ্লিষ্ট কাগজপত্র সংগ্রহ করুন।', 'স্থানীয় আইনজীবীর সাথে যোগাযোগ করুন।'],
  criminal: ['এফআইআর কপি সংগ্রহ করুন।', 'সাক্ষীর তালিকা প্রস্তুত করুন।', 'আইনজীবীর সাথে পরামর্শ করুন।'],
  family: ['বিবাহনামা সংগ্রহ করুন।', 'আদালতের নোটিস সংরক্ষণ করুন।', 'পারিবারিক আইনজীবীর সাথে কথা বলুন।'],
  property: ['দলিল ও খতিয়ান সংগ্রহ করুন।', 'মৌজা ম্যাপ যাচাই করুন।', 'সম্পত্তি আইনজীবীর সাথে পরামর্শ করুন।'],
  labor: ['চাকরির চুক্তি সংগ্রহ করুন।', 'বেতন স্লিপ সংরক্ষণ করুন।', 'শ্রম আইনজীবীর সাথে কথা বলুন।'],
  women_child: ['মেডিকেল রিপোর্ট সংগ্রহ করুন।', 'এফআইআর কপি সংগ্রহ করুন।', 'সহায়তা Kendrosের সাথে যোগাযোগ করুন।'],
};

const TEMPLATE_CHECKLIST: Record<CaseType, ChecklistItem[]> = {
  bail: TEMPLATE_ITEMS.bail.map((name) => ({
    template_id: null,
    item_name_bn: name,
    importance: 'high',
    reason_bn: 'মামলার জন্য প্রয়োজনীয় মূল দলিল।',
  })),
  criminal: TEMPLATE_ITEMS.criminal.map((name) => ({
    template_id: null,
    item_name_bn: name,
    importance: 'high',
    reason_bn: 'মামলার জন্য প্রয়োজনীয় মূল দলিল।',
  })),
  family: TEMPLATE_ITEMS.family.map((name) => ({
    template_id: null,
    item_name_bn: name,
    importance: 'high',
    reason_bn: 'মামলার জন্য প্রয়োজনীয় মূল দলিল।',
  })),
  property: TEMPLATE_ITEMS.property.map((name) => ({
    template_id: null,
    item_name_bn: name,
    importance: 'high',
    reason_bn: 'মামলার জন্য প্রয়োজনীয় মূল দলিল।',
  })),
  labor: TEMPLATE_ITEMS.labor.map((name) => ({
    template_id: null,
    item_name_bn: name,
    importance: 'high',
    reason_bn: 'মামলার জন্য প্রয়োজনীয় মূল দলিল।',
  })),
  women_child: TEMPLATE_ITEMS.women_child.map((name) => ({
    template_id: null,
    item_name_bn: name,
    importance: 'high',
    reason_bn: 'মামলার জন্য প্রয়োজনীয় মূল দলিল।',
  })),
};

const TEMPLATE_QUESTIONS: Record<CaseType, string[]> = {
  bail: ['পরবর্তী শুনানির তারিখ কী?'],
  criminal: ['পরবর্তী শুনানির তারিখ কী?', 'দীর্ঘমেয়াদে কী কী দলিল লাগবে?'],
  family: ['পরবর্তী শুনানির তারিখ কী?', 'ভরণপোষণের পরিমাণ কত হবে?'],
  property: ['পরবর্তী শুনানির তারিখ কী?', 'মালিকানা প্রমাণের জন্য কী কী দলিল লাগবে?'],
  labor: ['পরবর্তী শুনানির তারিখ কী?', 'ব kündigti নোটিস কবে পেয়েছেন?'],
  women_child: ['পরবর্তী শুনানির তারিখ কী?', 'সুরক্ষার জন্য কী পদক্ষেপ নেওয়া যাবে?'],
};

export function buildTemplateFallback(input: TemplateFallbackInput): TriageResponseBody {
  const checklist = TEMPLATE_CHECKLIST[input.case_type];

  return {
    case_type: input.case_type,
    urgency: 'medium',
    overview_bn: TEMPLATE_OVERVIEW[input.case_type],
    actions_bn: TEMPLATE_ACTIONS[input.case_type],
    checklist,
    questions_to_ask_lawyer_bn: TEMPLATE_QUESTIONS[input.case_type],
    disclaimer_bn: DISCLAIMER_TRIAGE,
    model: 'template',
    prompt_version: TRIAGE_PROMPT_VERSION,
    cached: false,
    fallback_used: false,
    citations: [],
  };
}

export class TemplateAIService {
  triage(input: TemplateFallbackInput): TriageResponseBody {
    return buildTemplateFallback(input);
  }
}
