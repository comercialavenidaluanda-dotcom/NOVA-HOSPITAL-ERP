DO $migration$
DECLARE
  v_definition text;
  v_marker text := 'v_contact_email !~* ';
  v_start integer;
  v_end integer;
  v_new_pattern text := $new$^[A-Z0-9._%+-]+@[A-Z0-9.-]+\.[A-Z]{2,}$$new$;
BEGIN
  SELECT pg_get_functiondef('core.register_organization_account(jsonb)'::regprocedure)
    INTO v_definition;

  v_start := position(v_marker IN v_definition);
  IF v_start = 0 THEN
    RAISE EXCEPTION 'Contact email validator not found; migration stopped safely';
  END IF;

  v_start := v_start + length(v_marker) + 1;
  v_end := position($end$' then$end$ IN substring(v_definition FROM v_start));
  IF v_end = 0 THEN
    RAISE EXCEPTION 'Contact email pattern boundary not found; migration stopped safely';
  END IF;
  v_end := v_start + v_end - 2;

  v_definition := overlay(v_definition placing v_new_pattern from v_start for v_end - v_start + 1);
  EXECUTE v_definition;
END
$migration$;