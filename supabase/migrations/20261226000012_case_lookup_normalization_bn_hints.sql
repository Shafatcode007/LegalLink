-- db/migrations/20261226000012_case_lookup_normalization_bn_hints.sql
-- Case lookup input tolerance (additive). Signatures, grants, JSON shape and
-- the three-tier order from 20261225000004 are unchanged.
--
-- normalize_case_number is deliberately NOT changed: its rules are pinned by
-- case_lookup_test.sql (CK-03, CK-05) and case exports depend on it. The
-- wider matching lives in canonical_case_number, used only by the lookup.
--
--   1. canonical_case_number  (private): Bangla/dotted/unhyphenated -> CR-455/2026
--   2. normalize_bd_district  (private): Bangla and older spellings -> Chattogram
--   3. lookup_case_by_number: uses both, matches a prefix-less number only
--      when exactly one row fits, and suggests bail for BB numbers.

-- =====================================================================
-- 1. canonical_case_number
-- =====================================================================
create or replace function public.canonical_case_number(p_input text)
returns text
language plpgsql
immutable
set search_path = public, extensions as $$
declare
  -- Separators tolerated inside a prefix and between it and the digits.
  c_sep constant text := '[. -]*';
  v text;
  r record;
begin
  -- NFC makes the two encodings of nukta letters identical. Dash variants
  -- become '-', no-break space becomes a space, zero-width marks vanish.
  v := public.normalize_case_number(
    translate(
      normalize(p_input, NFC),
      U&'\2010\2011\2012\2013\2014\2212\00A0\200B\200C\200D\FEFF',
      '------ '
    )
  );

  for r in
    select * from (values
      ('CR',   array['C', 'R']),    ('CR',   array['সি', 'আর']),
      ('GR',   array['G', 'R']),    ('GR',   array['জি', 'আর']),
      ('BB',   array['B', 'B']),    ('BB',   array['বি', 'বি']),
      ('FC',   array['F', 'C']),    ('FC',   array['এফ', 'সি']),
      ('TS',   array['T', 'S']),    ('TS',   array['টি', 'এস']),
      ('LC',   array['L', 'C']),    ('LC',   array['এল', 'সি']),
      ('WC',   array['W', 'C']),    ('WC',   array['ডব্লিউ', 'সি']),
      ('NARI', array['NARI']),      ('NARI', array['নারী']),
      ('NARI', array['নারী', 'ও', 'শিশু'])
    ) as t(prefix, parts)
  loop
    if v ~ ('^' || array_to_string(r.parts, c_sep) || c_sep || '[0-9]') then
      return regexp_replace(
        v, '^' || array_to_string(r.parts, c_sep) || c_sep, r.prefix || '-');
    end if;
  end loop;
  return v;
end $$;

-- =====================================================================
-- 2. normalize_bd_district: 64 districts, current official spellings.
--    Unknown names pass through trimmed; blank becomes NULL.
-- =====================================================================
create or replace function public.normalize_bd_district(p_district text)
returns text
language sql
immutable
set search_path = public, extensions as $$
  with input as (
    select nullif(btrim(regexp_replace(
      translate(normalize(p_district, NFC),
                U&'\00A0\200B\200C\200D\FEFF', ' '),
      '[[:space:]]+', ' ', 'g')), '') as name
  )
  select coalesce(
    (select d.canonical from (values
      ('Bagerhat', array['বাগেরহাট']),
      ('Bandarban', array['বান্দরবান']),
      ('Barguna', array['বরগুনা']),
      ('Barishal', array['barisal', 'বরিশাল']),
      ('Bhola', array['ভোলা']),
      ('Bogura', array['bogra', 'বগুড়া']),
      ('Brahmanbaria', array['ব্রাহ্মণবাড়িয়া', 'ব্রাহ্মনবাড়িয়া']),
      ('Chandpur', array['চাঁদপুর']),
      ('Chapainawabganj', array['chapai nawabganj', 'nawabganj', 'চাঁপাইনবাবগঞ্জ', 'চাঁপাই নবাবগঞ্জ']),
      ('Chattogram', array['chittagong', 'চট্টগ্রাম']),
      ('Chuadanga', array['চুয়াডাঙ্গা']),
      ('Cox''s Bazar', array['coxs bazar', 'cox’s bazar', 'কক্সবাজার']),
      ('Cumilla', array['comilla', 'কুমিল্লা']),
      ('Dhaka', array['ঢাকা']),
      ('Dinajpur', array['দিনাজপুর']),
      ('Faridpur', array['ফরিদপুর']),
      ('Feni', array['ফেনী']),
      ('Gaibandha', array['গাইবান্ধা']),
      ('Gazipur', array['গাজীপুর']),
      ('Gopalganj', array['গোপালগঞ্জ']),
      ('Habiganj', array['হবিগঞ্জ']),
      ('Jamalpur', array['জামালপুর']),
      ('Jashore', array['jessore', 'যশোর']),
      ('Jhalokathi', array['jhalokati', 'jhalakathi', 'ঝালকাঠি']),
      ('Jhenaidah', array['jhenaidaha', 'ঝিনাইদহ']),
      ('Joypurhat', array['জয়পুরহাট']),
      ('Khagrachhari', array['khagrachari', 'খাগড়াছড়ি']),
      ('Khulna', array['খুলনা']),
      ('Kishoreganj', array['কিশোরগঞ্জ']),
      ('Kurigram', array['কুড়িগ্রাম']),
      ('Kushtia', array['কুষ্টিয়া']),
      ('Lakshmipur', array['laxmipur', 'লক্ষ্মীপুর', 'লক্ষীপুর']),
      ('Lalmonirhat', array['লালমনিরহাট']),
      ('Madaripur', array['মাদারীপুর']),
      ('Magura', array['মাগুরা']),
      ('Manikganj', array['মানিকগঞ্জ']),
      ('Meherpur', array['মেহেরপুর']),
      ('Moulvibazar', array['maulvibazar', 'মৌলভীবাজার']),
      ('Munshiganj', array['মুন্সিগঞ্জ', 'মুন্সীগঞ্জ']),
      ('Mymensingh', array['ময়মনসিংহ']),
      ('Naogaon', array['নওগাঁ']),
      ('Narail', array['নড়াইল']),
      ('Narayanganj', array['নারায়ণগঞ্জ']),
      ('Narsingdi', array['নরসিংদী']),
      ('Natore', array['নাটোর']),
      ('Netrokona', array['netrakona', 'নেত্রকোনা', 'নেত্রকোণা']),
      ('Nilphamari', array['নীলফামারী']),
      ('Noakhali', array['নোয়াখালী']),
      ('Pabna', array['পাবনা']),
      ('Panchagarh', array['পঞ্চগড়']),
      ('Patuakhali', array['পটুয়াখালী']),
      ('Pirojpur', array['পিরোজপুর']),
      ('Rajbari', array['রাজবাড়ী', 'রাজবাড়ি']),
      ('Rajshahi', array['রাজশাহী']),
      ('Rangamati', array['রাঙ্গামাটি', 'রাঙামাটি']),
      ('Rangpur', array['রংপুর']),
      ('Satkhira', array['সাতক্ষীরা']),
      ('Shariatpur', array['শরীয়তপুর']),
      ('Sherpur', array['শেরপুর']),
      ('Sirajganj', array['সিরাজগঞ্জ']),
      ('Sunamganj', array['সুনামগঞ্জ']),
      ('Sylhet', array['সিলেট']),
      ('Tangail', array['টাঙ্গাইল', 'টাঙাইল']),
      ('Thakurgaon', array['ঠাকুরগাঁও'])
    ) as d(canonical, aliases)
     where lower(d.canonical) = lower(input.name)
        or exists (select 1 from unnest(d.aliases) a
                    where normalize(a, NFC) = lower(input.name))),
    input.name)
  from input;
$$;

-- =====================================================================
-- 3. lookup_case_by_number (same signature, tiers and JSON keys). Existing
--    grants survive CREATE OR REPLACE. Own-case search stays client-only.
-- =====================================================================
create or replace function public.lookup_case_by_number(
  p_case_number text,
  p_district text default null,
  p_court text default null
)
returns jsonb
language plpgsql stable security definer
set search_path = public, extensions as $$
declare
  v_uid uuid := auth.uid();
  v_raw text := btrim(coalesce(p_case_number, ''));
  v_norm text;
  v_district text := lower(public.normalize_bd_district(p_district));
  v_court text := nullif(btrim(coalesce(p_court, '')), '');
  v_suffix text;
  v_ids uuid[];
  v_own_matches int := 0;
  v_own public.cases;
  v_records jsonb;
  v_suggestion text;
begin
  if v_uid is null then
    raise exception 'session_required';
  end if;
  if char_length(v_raw) < 2 or char_length(v_raw) > 80 then
    raise exception 'invalid_case_number';
  end if;
  v_norm := public.canonical_case_number(p_case_number);
  -- '455/2026' may stand for '<prefix>-455/2026', but only if unambiguous.
  if v_norm ~ '^[0-9]+/[0-9]{4}$' then
    v_suffix := '-' || v_norm;
  end if;

  -- Tier 1: the CALLER'S OWN cases only — client_id is pinned to auth.uid(),
  -- so another user's private case_number can never surface here.
  select c.* into v_own
    from public.cases c
   where c.client_id = v_uid
     and public.canonical_case_number(c.case_number) = v_norm
     and (v_district is null
          or lower(public.normalize_bd_district(c.district)) = v_district)
     and (v_court is null
          or lower(btrim(c.court)) = lower(v_court))
   -- A number stored exactly as typed still wins over a looser match.
   order by (public.normalize_case_number(c.case_number)
             = public.normalize_case_number(p_case_number)) desc,
            c.created_at desc
   limit 1;
  if v_own.id is null and v_suffix is not null then
    select array_agg(c.id), count(*) into v_ids, v_own_matches
      from public.cases c
     where c.client_id = v_uid
       and right(public.canonical_case_number(c.case_number),
                 length(v_suffix)) = v_suffix
       and (v_district is null
            or lower(public.normalize_bd_district(c.district)) = v_district)
       and (v_court is null
            or lower(btrim(c.court)) = lower(v_court));
    if v_own_matches = 1 then
      select c.* into v_own from public.cases c where c.id = v_ids[1];
    end if;
  end if;
  if v_own.id is not null then
    return jsonb_build_object(
      'match_source', 'own_case',
      'normalized_case_number', v_norm,
      'own_case_id', v_own.id,
      'own_case_type', v_own.case_type,
      'own_case_district', v_own.district,
      'own_case_court', v_own.court,
      'own_case_state', v_own.state,
      'public_records', '[]'::jsonb,
      'suggested_case_type', null
    );
  end if;

  -- Tier 2: non-PII public snapshot rows (explicit column whitelist below;
  -- no client_id / phone / nid / notes keys can ever leak because they do
  -- not exist on this table).
  select array_agg(r.id) into v_ids
    from public.public_case_records r
   where public.canonical_case_number(r.case_number_norm) = v_norm
     and (v_district is null
          or lower(public.normalize_bd_district(r.district)) = v_district)
     and (v_court is null
          or lower(btrim(r.court)) = lower(v_court));
  -- Several own cases already fit: guessing a public record would mislead.
  if v_ids is null and v_suffix is not null and v_own_matches = 0 then
    select array_agg(r.id) into v_ids
      from public.public_case_records r
     where right(public.canonical_case_number(r.case_number_norm),
                 length(v_suffix)) = v_suffix
       and (v_district is null
            or lower(public.normalize_bd_district(r.district)) = v_district)
       and (v_court is null
            or lower(btrim(r.court)) = lower(v_court));
    if cardinality(v_ids) > 1 then
      v_ids := null;
    end if;
  end if;
  select coalesce(jsonb_agg(row_json order by synced_at desc),
                  '[]'::jsonb)
    into v_records
    from (
      select jsonb_build_object(
               'id', r.id,
               'case_number', r.case_number,
               'case_type', r.case_type,
               'court', r.court,
               'district', r.district,
               'filing_year', r.filing_year,
               'status_label_bn', r.status_label_bn,
               'status_label_en', r.status_label_en,
               'last_hearing_date', r.last_hearing_date,
               'next_hearing_date', r.next_hearing_date,
               'source_name', r.source_name,
               'synced_at', r.synced_at,
               'is_demo_seed', r.is_demo_seed
             ) as row_json,
             r.synced_at
        from public.public_case_records r
       where r.id = any(v_ids)
       order by r.synced_at desc
       limit 10
    ) sub;
  if jsonb_array_length(v_records) > 0 then
    return jsonb_build_object(
      'match_source', 'public_record',
      'normalized_case_number', v_norm,
      'own_case_id', null,
      'public_records', v_records,
      'suggested_case_type', null
    );
  end if;

  -- Tier 3: not found. The payload is IDENTICAL whether the number belongs
  -- to someone else's private case or never existed (anti-enumeration).
  -- suggested_case_type is a documented, editable prefix hint only:
  --   GR|CR -> criminal, BB -> bail, FC -> family, TS -> property, LC -> labor,
  --   NARI|WC -> women_child, anything else -> null.
  v_suggestion := case
    when v_norm ~ '^(GR|CR)' then 'criminal'
    when v_norm ~ '^BB' then 'bail'
    when v_norm ~ '^FC' then 'family'
    when v_norm ~ '^TS' then 'property'
    when v_norm ~ '^LC' then 'labor'
    when v_norm ~ '^(NARI|WC)' then 'women_child'
    else null
  end;
  return jsonb_build_object(
    'match_source', 'not_found',
    'normalized_case_number', v_norm,
    'own_case_id', null,
    'public_records', '[]'::jsonb,
    'suggested_case_type', v_suggestion
  );
end $$;

-- =====================================================================
-- 4. Both helpers are reachable only through the definer RPC above.
-- =====================================================================
revoke execute on function public.canonical_case_number(text)
  from public, anon, authenticated, service_role;
revoke execute on function public.normalize_bd_district(text)
  from public, anon, authenticated, service_role;
