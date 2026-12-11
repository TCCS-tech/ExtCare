SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET transaction_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: extcare; Type: SCHEMA; Schema: -; Owner: -
--

CREATE SCHEMA extcare;


--
-- Name: role_enum; Type: TYPE; Schema: extcare; Owner: -
--

CREATE TYPE extcare.role_enum AS ENUM (
    'Admin',
    'User'
);


--
-- Name: attendance_enforce_visit_rules(); Type: FUNCTION; Schema: extcare; Owner: -
--

CREATE FUNCTION extcare.attendance_enforce_visit_rules() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  IF NEW.checkout IS NOT NULL AND NEW.checkout < NEW.checkin THEN
    RAISE EXCEPTION
      'checkout (%) must be at or after checkin (%)',
      NEW.checkout, NEW.checkin
      USING ERRCODE = 'check_violation';
  END IF;

  IF NEW.checkout IS NOT NULL AND
    (NEW.checkout AT TIME ZONE 'America/Los_Angeles')::date <>
    (NEW.checkin AT TIME ZONE 'America/Los_Angeles')::date THEN
    RAISE EXCEPTION
      'checkin (%) and checkout (%) must be on the same Pacific day',
      NEW.checkin, NEW.checkout
      USING ERRCODE = 'check_violation';
  END IF;

  IF TG_OP = 'INSERT' OR NEW.checkout IS NULL THEN
    -- Serialize competing inserts, including visits already checked out.
    PERFORM 1 FROM students WHERE id = NEW.student_id FOR NO KEY UPDATE;

    IF EXISTS (
      SELECT 1
      FROM attendance a
      WHERE a.student_id = NEW.student_id
        AND a.checkout IS NULL
        AND (TG_OP = 'INSERT' OR a.id IS DISTINCT FROM OLD.id)
    ) THEN
      RAISE EXCEPTION
        'student % already has an open checkin; checkout first',
        NEW.student_id
        USING ERRCODE = 'exclusion_violation';
    END IF;
  END IF;

  RETURN NEW;
END;
$$;


--
-- Name: version_document(); Type: FUNCTION; Schema: extcare; Owner: -
--

CREATE FUNCTION extcare.version_document() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
  INSERT INTO extcare.versions (created_at, table_name, data)
  VALUES (clock_timestamp(), TG_TABLE_NAME, to_jsonb(OLD));
  RETURN OLD;
END;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: ar_internal_metadata; Type: TABLE; Schema: extcare; Owner: -
--

CREATE TABLE extcare.ar_internal_metadata (
    key character varying NOT NULL,
    value character varying,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);


--
-- Name: attendance; Type: TABLE; Schema: extcare; Owner: -
--

CREATE TABLE extcare.attendance (
    id bigint NOT NULL,
    student_id bigint NOT NULL,
    day date NOT NULL,
    checkin timestamp with time zone NOT NULL,
    checkout timestamp with time zone,
    checkin_by bigint NOT NULL,
    pickup_notes text,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    no_charge boolean DEFAULT false NOT NULL,
    CONSTRAINT attendance_checkout_after_checkin CHECK (((checkout IS NULL) OR (checkout >= checkin)))
);


--
-- Name: attendance_id_seq; Type: SEQUENCE; Schema: extcare; Owner: -
--

CREATE SEQUENCE extcare.attendance_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: attendance_id_seq; Type: SEQUENCE OWNED BY; Schema: extcare; Owner: -
--

ALTER SEQUENCE extcare.attendance_id_seq OWNED BY extcare.attendance.id;


--
-- Name: billing_records; Type: TABLE; Schema: extcare; Owner: -
--

CREATE TABLE extcare.billing_records (
    id bigint NOT NULL,
    student_id bigint NOT NULL,
    day date NOT NULL,
    am_cents integer DEFAULT 0 NOT NULL,
    pm_cents integer DEFAULT 0 NOT NULL,
    late_fee_cents integer DEFAULT 0 NOT NULL,
    total_cents integer DEFAULT 0 NOT NULL,
    notes text,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    billing_category text
);


--
-- Name: billing_records_id_seq; Type: SEQUENCE; Schema: extcare; Owner: -
--

CREATE SEQUENCE extcare.billing_records_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: billing_records_id_seq; Type: SEQUENCE OWNED BY; Schema: extcare; Owner: -
--

ALTER SEQUENCE extcare.billing_records_id_seq OWNED BY extcare.billing_records.id;


--
-- Name: documents; Type: TABLE; Schema: extcare; Owner: -
--

CREATE TABLE extcare.documents (
    id bigint NOT NULL,
    title text NOT NULL,
    body text DEFAULT ''::text NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);


--
-- Name: documents_id_seq; Type: SEQUENCE; Schema: extcare; Owner: -
--

CREATE SEQUENCE extcare.documents_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: documents_id_seq; Type: SEQUENCE OWNED BY; Schema: extcare; Owner: -
--

ALTER SEQUENCE extcare.documents_id_seq OWNED BY extcare.documents.id;


--
-- Name: extended_care_schedules; Type: TABLE; Schema: extcare; Owner: -
--

CREATE TABLE extcare.extended_care_schedules (
    id bigint NOT NULL,
    day date,
    start_time time without time zone NOT NULL,
    end_time time without time zone NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    day_of_week character varying,
    CONSTRAINT extended_care_schedule_date_or_weekday CHECK (((day IS NULL) OR (day_of_week IS NULL))),
    CONSTRAINT extended_care_schedule_end_after_start CHECK ((end_time > start_time))
);


--
-- Name: extended_care_schedules_id_seq; Type: SEQUENCE; Schema: extcare; Owner: -
--

CREATE SEQUENCE extcare.extended_care_schedules_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: extended_care_schedules_id_seq; Type: SEQUENCE OWNED BY; Schema: extcare; Owner: -
--

ALTER SEQUENCE extcare.extended_care_schedules_id_seq OWNED BY extcare.extended_care_schedules.id;


--
-- Name: schema_migrations; Type: TABLE; Schema: extcare; Owner: -
--

CREATE TABLE extcare.schema_migrations (
    version character varying NOT NULL
);


--
-- Name: school_year_rollovers; Type: TABLE; Schema: extcare; Owner: -
--

CREATE TABLE extcare.school_year_rollovers (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    status character varying DEFAULT 'pending'::character varying NOT NULL,
    backup_key character varying NOT NULL,
    fingerprints jsonb DEFAULT '{}'::jsonb NOT NULL,
    downloaded_at timestamp(6) with time zone,
    completed_at timestamp(6) with time zone,
    error_message text,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT school_year_rollovers_status CHECK (((status)::text = ANY ((ARRAY['pending'::character varying, 'generating'::character varying, 'ready'::character varying, 'failed'::character varying, 'completed'::character varying])::text[])))
);


--
-- Name: school_year_rollovers_id_seq; Type: SEQUENCE; Schema: extcare; Owner: -
--

CREATE SEQUENCE extcare.school_year_rollovers_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: school_year_rollovers_id_seq; Type: SEQUENCE OWNED BY; Schema: extcare; Owner: -
--

ALTER SEQUENCE extcare.school_year_rollovers_id_seq OWNED BY extcare.school_year_rollovers.id;


--
-- Name: sessions; Type: TABLE; Schema: extcare; Owner: -
--

CREATE TABLE extcare.sessions (
    id bigint NOT NULL,
    user_id bigint NOT NULL,
    ip_address character varying,
    user_agent character varying,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL
);


--
-- Name: sessions_id_seq; Type: SEQUENCE; Schema: extcare; Owner: -
--

CREATE SEQUENCE extcare.sessions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: sessions_id_seq; Type: SEQUENCE OWNED BY; Schema: extcare; Owner: -
--

ALTER SEQUENCE extcare.sessions_id_seq OWNED BY extcare.sessions.id;


--
-- Name: students; Type: TABLE; Schema: extcare; Owner: -
--

CREATE TABLE extcare.students (
    id bigint NOT NULL,
    first_name text NOT NULL,
    last_name text NOT NULL,
    grade integer NOT NULL,
    blackbaud_id text NOT NULL,
    student_id text NOT NULL,
    guardians text[] DEFAULT '{}'::text[] NOT NULL,
    notes text,
    staff boolean DEFAULT false NOT NULL,
    prepaid_am boolean DEFAULT false NOT NULL,
    prepaid_pm boolean DEFAULT false NOT NULL,
    hidden boolean DEFAULT false NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    additional_adults text[] DEFAULT '{}'::text[] NOT NULL,
    alert text
);


--
-- Name: students_id_seq; Type: SEQUENCE; Schema: extcare; Owner: -
--

CREATE SEQUENCE extcare.students_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: students_id_seq; Type: SEQUENCE OWNED BY; Schema: extcare; Owner: -
--

ALTER SEQUENCE extcare.students_id_seq OWNED BY extcare.students.id;


--
-- Name: tasks; Type: TABLE; Schema: extcare; Owner: -
--

CREATE TABLE extcare.tasks (
    id bigint NOT NULL,
    title text NOT NULL,
    description text,
    created_by_id bigint NOT NULL,
    status character varying DEFAULT 'todo'::character varying NOT NULL,
    priority integer DEFAULT 0 NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    CONSTRAINT tasks_status_valid CHECK (((status)::text = ANY ((ARRAY['todo'::character varying, 'done'::character varying])::text[])))
);


--
-- Name: tasks_id_seq; Type: SEQUENCE; Schema: extcare; Owner: -
--

CREATE SEQUENCE extcare.tasks_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: tasks_id_seq; Type: SEQUENCE OWNED BY; Schema: extcare; Owner: -
--

ALTER SEQUENCE extcare.tasks_id_seq OWNED BY extcare.tasks.id;


--
-- Name: users; Type: TABLE; Schema: extcare; Owner: -
--

CREATE TABLE extcare.users (
    id bigint NOT NULL,
    email text NOT NULL,
    role extcare.role_enum DEFAULT 'User'::extcare.role_enum NOT NULL,
    password_digest character varying NOT NULL,
    created_at timestamp(6) with time zone NOT NULL,
    updated_at timestamp(6) with time zone NOT NULL,
    google_uid character varying
);


--
-- Name: users_id_seq; Type: SEQUENCE; Schema: extcare; Owner: -
--

CREATE SEQUENCE extcare.users_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: users_id_seq; Type: SEQUENCE OWNED BY; Schema: extcare; Owner: -
--

ALTER SEQUENCE extcare.users_id_seq OWNED BY extcare.users.id;


--
-- Name: versions; Type: TABLE; Schema: extcare; Owner: -
--

CREATE TABLE extcare.versions (
    id bigint NOT NULL,
    created_at timestamp(6) with time zone DEFAULT CURRENT_TIMESTAMP NOT NULL,
    table_name text NOT NULL,
    data jsonb NOT NULL
);


--
-- Name: versions_id_seq; Type: SEQUENCE; Schema: extcare; Owner: -
--

CREATE SEQUENCE extcare.versions_id_seq
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: versions_id_seq; Type: SEQUENCE OWNED BY; Schema: extcare; Owner: -
--

ALTER SEQUENCE extcare.versions_id_seq OWNED BY extcare.versions.id;


--
-- Name: attendance id; Type: DEFAULT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.attendance ALTER COLUMN id SET DEFAULT nextval('extcare.attendance_id_seq'::regclass);


--
-- Name: billing_records id; Type: DEFAULT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.billing_records ALTER COLUMN id SET DEFAULT nextval('extcare.billing_records_id_seq'::regclass);


--
-- Name: documents id; Type: DEFAULT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.documents ALTER COLUMN id SET DEFAULT nextval('extcare.documents_id_seq'::regclass);


--
-- Name: extended_care_schedules id; Type: DEFAULT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.extended_care_schedules ALTER COLUMN id SET DEFAULT nextval('extcare.extended_care_schedules_id_seq'::regclass);


--
-- Name: school_year_rollovers id; Type: DEFAULT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.school_year_rollovers ALTER COLUMN id SET DEFAULT nextval('extcare.school_year_rollovers_id_seq'::regclass);


--
-- Name: sessions id; Type: DEFAULT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.sessions ALTER COLUMN id SET DEFAULT nextval('extcare.sessions_id_seq'::regclass);


--
-- Name: students id; Type: DEFAULT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.students ALTER COLUMN id SET DEFAULT nextval('extcare.students_id_seq'::regclass);


--
-- Name: tasks id; Type: DEFAULT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.tasks ALTER COLUMN id SET DEFAULT nextval('extcare.tasks_id_seq'::regclass);


--
-- Name: users id; Type: DEFAULT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.users ALTER COLUMN id SET DEFAULT nextval('extcare.users_id_seq'::regclass);


--
-- Name: versions id; Type: DEFAULT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.versions ALTER COLUMN id SET DEFAULT nextval('extcare.versions_id_seq'::regclass);


--
-- Name: ar_internal_metadata ar_internal_metadata_pkey; Type: CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.ar_internal_metadata
    ADD CONSTRAINT ar_internal_metadata_pkey PRIMARY KEY (key);


--
-- Name: attendance attendance_pkey; Type: CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.attendance
    ADD CONSTRAINT attendance_pkey PRIMARY KEY (id);


--
-- Name: billing_records billing_records_pkey; Type: CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.billing_records
    ADD CONSTRAINT billing_records_pkey PRIMARY KEY (id);


--
-- Name: documents documents_pkey; Type: CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.documents
    ADD CONSTRAINT documents_pkey PRIMARY KEY (id);


--
-- Name: extended_care_schedules extended_care_schedules_pkey; Type: CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.extended_care_schedules
    ADD CONSTRAINT extended_care_schedules_pkey PRIMARY KEY (id);


--
-- Name: schema_migrations schema_migrations_pkey; Type: CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.schema_migrations
    ADD CONSTRAINT schema_migrations_pkey PRIMARY KEY (version);


--
-- Name: school_year_rollovers school_year_rollovers_pkey; Type: CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.school_year_rollovers
    ADD CONSTRAINT school_year_rollovers_pkey PRIMARY KEY (id);


--
-- Name: sessions sessions_pkey; Type: CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.sessions
    ADD CONSTRAINT sessions_pkey PRIMARY KEY (id);


--
-- Name: students students_pkey; Type: CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.students
    ADD CONSTRAINT students_pkey PRIMARY KEY (id);


--
-- Name: tasks tasks_pkey; Type: CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.tasks
    ADD CONSTRAINT tasks_pkey PRIMARY KEY (id);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (id);


--
-- Name: versions versions_pkey; Type: CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.versions
    ADD CONSTRAINT versions_pkey PRIMARY KEY (id);


--
-- Name: attendance_one_open_per_student; Type: INDEX; Schema: extcare; Owner: -
--

CREATE UNIQUE INDEX attendance_one_open_per_student ON extcare.attendance USING btree (student_id) WHERE (checkout IS NULL);


--
-- Name: index_attendance_on_checkin_by; Type: INDEX; Schema: extcare; Owner: -
--

CREATE INDEX index_attendance_on_checkin_by ON extcare.attendance USING btree (checkin_by);


--
-- Name: index_attendance_on_student_id; Type: INDEX; Schema: extcare; Owner: -
--

CREATE INDEX index_attendance_on_student_id ON extcare.attendance USING btree (student_id);


--
-- Name: index_attendance_on_student_id_and_day; Type: INDEX; Schema: extcare; Owner: -
--

CREATE INDEX index_attendance_on_student_id_and_day ON extcare.attendance USING btree (student_id, day);


--
-- Name: index_billing_records_on_student_id; Type: INDEX; Schema: extcare; Owner: -
--

CREATE INDEX index_billing_records_on_student_id ON extcare.billing_records USING btree (student_id);


--
-- Name: index_billing_records_on_student_id_and_day; Type: INDEX; Schema: extcare; Owner: -
--

CREATE UNIQUE INDEX index_billing_records_on_student_id_and_day ON extcare.billing_records USING btree (student_id, day);


--
-- Name: index_extended_care_schedules_default; Type: INDEX; Schema: extcare; Owner: -
--

CREATE UNIQUE INDEX index_extended_care_schedules_default ON extcare.extended_care_schedules USING btree (day) WHERE ((day IS NULL) AND (day_of_week IS NULL));


--
-- Name: index_extended_care_schedules_on_date; Type: INDEX; Schema: extcare; Owner: -
--

CREATE UNIQUE INDEX index_extended_care_schedules_on_date ON extcare.extended_care_schedules USING btree (day) WHERE (day IS NOT NULL);


--
-- Name: index_extended_care_schedules_on_day_of_week; Type: INDEX; Schema: extcare; Owner: -
--

CREATE UNIQUE INDEX index_extended_care_schedules_on_day_of_week ON extcare.extended_care_schedules USING btree (day_of_week) WHERE (day_of_week IS NOT NULL);


--
-- Name: index_school_year_rollovers_on_backup_key; Type: INDEX; Schema: extcare; Owner: -
--

CREATE UNIQUE INDEX index_school_year_rollovers_on_backup_key ON extcare.school_year_rollovers USING btree (backup_key);


--
-- Name: index_school_year_rollovers_on_user_id; Type: INDEX; Schema: extcare; Owner: -
--

CREATE INDEX index_school_year_rollovers_on_user_id ON extcare.school_year_rollovers USING btree (user_id);


--
-- Name: index_sessions_on_user_id; Type: INDEX; Schema: extcare; Owner: -
--

CREATE INDEX index_sessions_on_user_id ON extcare.sessions USING btree (user_id);


--
-- Name: index_students_on_blackbaud_id_and_student_id; Type: INDEX; Schema: extcare; Owner: -
--

CREATE UNIQUE INDEX index_students_on_blackbaud_id_and_student_id ON extcare.students USING btree (blackbaud_id, student_id);


--
-- Name: index_students_on_first_name; Type: INDEX; Schema: extcare; Owner: -
--

CREATE INDEX index_students_on_first_name ON extcare.students USING btree (first_name);


--
-- Name: index_students_on_grade; Type: INDEX; Schema: extcare; Owner: -
--

CREATE INDEX index_students_on_grade ON extcare.students USING btree (grade);


--
-- Name: index_students_on_last_name; Type: INDEX; Schema: extcare; Owner: -
--

CREATE INDEX index_students_on_last_name ON extcare.students USING btree (last_name);


--
-- Name: index_tasks_on_created_by_id; Type: INDEX; Schema: extcare; Owner: -
--

CREATE INDEX index_tasks_on_created_by_id ON extcare.tasks USING btree (created_by_id);


--
-- Name: index_tasks_on_status_and_priority_and_id; Type: INDEX; Schema: extcare; Owner: -
--

CREATE INDEX index_tasks_on_status_and_priority_and_id ON extcare.tasks USING btree (status, priority, id);


--
-- Name: index_users_on_email; Type: INDEX; Schema: extcare; Owner: -
--

CREATE UNIQUE INDEX index_users_on_email ON extcare.users USING btree (email);


--
-- Name: index_users_on_google_uid; Type: INDEX; Schema: extcare; Owner: -
--

CREATE UNIQUE INDEX index_users_on_google_uid ON extcare.users USING btree (google_uid);


--
-- Name: attendance attendance_enforce_visit_rules; Type: TRIGGER; Schema: extcare; Owner: -
--

CREATE TRIGGER attendance_enforce_visit_rules BEFORE INSERT OR UPDATE OF student_id, day, checkin, checkout ON extcare.attendance FOR EACH ROW EXECUTE FUNCTION extcare.attendance_enforce_visit_rules();


--
-- Name: documents documents_version_history; Type: TRIGGER; Schema: extcare; Owner: -
--

CREATE TRIGGER documents_version_history AFTER DELETE OR UPDATE ON extcare.documents FOR EACH ROW EXECUTE FUNCTION extcare.version_document();


--
-- Name: attendance fk_rails_0e61de1732; Type: FK CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.attendance
    ADD CONSTRAINT fk_rails_0e61de1732 FOREIGN KEY (checkin_by) REFERENCES extcare.users(id) ON DELETE RESTRICT;


--
-- Name: attendance fk_rails_385396d64f; Type: FK CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.attendance
    ADD CONSTRAINT fk_rails_385396d64f FOREIGN KEY (student_id) REFERENCES extcare.students(id) ON DELETE RESTRICT;


--
-- Name: billing_records fk_rails_5d2d21324c; Type: FK CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.billing_records
    ADD CONSTRAINT fk_rails_5d2d21324c FOREIGN KEY (student_id) REFERENCES extcare.students(id) ON DELETE RESTRICT;


--
-- Name: sessions fk_rails_758836b4f0; Type: FK CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.sessions
    ADD CONSTRAINT fk_rails_758836b4f0 FOREIGN KEY (user_id) REFERENCES extcare.users(id);


--
-- Name: school_year_rollovers fk_rails_820548da1c; Type: FK CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.school_year_rollovers
    ADD CONSTRAINT fk_rails_820548da1c FOREIGN KEY (user_id) REFERENCES extcare.users(id);


--
-- Name: tasks fk_rails_a362a150d3; Type: FK CONSTRAINT; Schema: extcare; Owner: -
--

ALTER TABLE ONLY extcare.tasks
    ADD CONSTRAINT fk_rails_a362a150d3 FOREIGN KEY (created_by_id) REFERENCES extcare.users(id);


--
-- PostgreSQL database dump complete
--

SET search_path TO extcare;

INSERT INTO "schema_migrations" (version) VALUES
('20261211091000'),
('20261005000000'),
('20260929010000'),
('20260928020000'),
('20260928010000'),
('20260925010000'),
('20260924040000'),
('20260924030000'),
('20260924020000'),
('20260924010000'),
('20260923012633'),
('20260923012632'),
('20260923012631'),
('20260923012630'),
('20260923010000');

