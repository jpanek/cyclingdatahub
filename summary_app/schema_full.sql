--
-- PostgreSQL database dump
--

-- Dumped from database version 14.18 (Homebrew)
-- Dumped by pg_dump version 14.18 (Homebrew)

SET statement_timeout = 0;
SET lock_timeout = 0;
SET idle_in_transaction_session_timeout = 0;
SET client_encoding = 'UTF8';
SET standard_conforming_strings = on;
SELECT pg_catalog.set_config('search_path', '', false);
SET check_function_bodies = false;
SET xmloption = content;
SET client_min_messages = warning;
SET row_security = off;

--
-- Name: update_updated_at_column(); Type: FUNCTION; Schema: public; Owner: -
--

CREATE FUNCTION public.update_updated_at_column() RETURNS trigger
    LANGUAGE plpgsql
    AS $$
BEGIN
    NEW.updated_at = NOW();
    RETURN NEW;
END;
$$;


SET default_tablespace = '';

SET default_table_access_method = heap;

--
-- Name: activities; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.activities (
    strava_id bigint NOT NULL,
    athlete_id bigint,
    name text,
    type text,
    start_date_local timestamp without time zone,
    distance double precision,
    moving_time integer,
    elapsed_time integer,
    total_elevation_gain double precision,
    average_speed double precision,
    max_speed double precision,
    average_watts double precision,
    max_watts double precision,
    weighted_average_watts double precision,
    kilojoules double precision,
    average_heartrate double precision,
    max_heartrate double precision,
    average_cadence double precision,
    suffer_score integer,
    achievement_count integer,
    kudos_count integer,
    map_polyline text,
    device_name text,
    raw_json jsonb,
    updated_at timestamp without time zone DEFAULT now(),
    summary_polyline text,
    min_lat double precision,
    max_lat double precision,
    min_lng double precision,
    max_lng double precision,
    needs_recalculation boolean DEFAULT false,
    streams_missing boolean DEFAULT false,
    device_watts boolean DEFAULT false,
    resource_state integer
);


--
-- Name: COLUMN activities.distance; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.activities.distance IS 'Distance in meters';


--
-- Name: COLUMN activities.weighted_average_watts; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.activities.weighted_average_watts IS 'Calculated Normalized Power (NP)';


--
-- Name: activity_analytics; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.activity_analytics (
    strava_id bigint NOT NULL,
    peak_5s integer,
    peak_1m integer,
    peak_5m integer,
    peak_20m integer,
    weighted_avg_power integer,
    baseline_ftp integer,
    variability_index double precision,
    efficiency_factor double precision,
    intensity_score double precision,
    max_vam integer,
    updated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
    aerobic_decoupling double precision,
    peak_5s_hr integer,
    peak_1m_hr integer,
    peak_5m_hr integer,
    peak_20m_hr integer,
    power_curve jsonb,
    training_stress_score double precision,
    power_tiz jsonb,
    hr_tiz jsonb,
    baseline_max_hr integer,
    classification text,
    hr_curve jsonb,
    cadence_curve jsonb,
    baseline_lthr integer
);


--
-- Name: activity_classification_meta; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.activity_classification_meta (
    slug text NOT NULL,
    display_name text NOT NULL,
    accent_color text NOT NULL,
    bg_color text NOT NULL,
    icon_class text DEFAULT 'bi-bicycle'::text
);


--
-- Name: activity_laps; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.activity_laps (
    lap_id bigint NOT NULL,
    strava_id bigint,
    lap_index integer,
    start_index integer,
    end_index integer,
    name text,
    distance double precision,
    moving_time integer,
    elapsed_time integer,
    total_elevation_gain double precision,
    average_speed double precision,
    max_speed double precision,
    average_watts numeric(6,2),
    average_heartrate double precision,
    max_heartrate double precision,
    average_cadence double precision,
    device_watts boolean,
    start_date_local timestamp without time zone,
    created_at timestamp without time zone DEFAULT now(),
    updated_at timestamp without time zone DEFAULT now(),
    is_manual boolean DEFAULT false,
    is_hidden boolean DEFAULT false,
    parent_lap_id bigint,
    weighted_avg_power numeric(6,2)
);


--
-- Name: activity_streams; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.activity_streams (
    id integer NOT NULL,
    strava_id bigint,
    time_series integer[],
    distance_series double precision[],
    velocity_series double precision[],
    heartrate_series integer[],
    cadence_series integer[],
    watts_series integer[],
    temp_series integer[],
    moving_series boolean[],
    latlng_series jsonb,
    updated_at timestamp without time zone DEFAULT now(),
    altitude_series double precision[]
);


--
-- Name: activity_streams_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.activity_streams_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: activity_streams_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.activity_streams_id_seq OWNED BY public.activity_streams.id;


--
-- Name: athlete_daily_metrics; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.athlete_daily_metrics (
    athlete_id bigint NOT NULL,
    date date NOT NULL,
    tss double precision DEFAULT 0,
    ctl double precision DEFAULT 0,
    atl double precision DEFAULT 0,
    tsb double precision DEFAULT 0
);


--
-- Name: coach_advice; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.coach_advice (
    id integer NOT NULL,
    athlete_id bigint NOT NULL,
    strava_id bigint NOT NULL,
    advice_json jsonb NOT NULL,
    generated_at timestamp without time zone DEFAULT CURRENT_TIMESTAMP,
    goal character varying(200),
    model_name character varying(255),
    system_instruction text,
    prompt text,
    athlete_context_json jsonb
);


--
-- Name: coach_advice_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.coach_advice_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: coach_advice_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.coach_advice_id_seq OWNED BY public.coach_advice.id;


--
-- Name: training_zones; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.training_zones (
    id integer NOT NULL,
    category character varying(20) NOT NULL,
    zone_no integer,
    min_val numeric(6,2) NOT NULL,
    max_val numeric(6,2) NOT NULL,
    zone_name character varying(50),
    description text,
    color_code character varying(20),
    is_percentage boolean DEFAULT false,
    calculation_basis character varying(20)
);


--
-- Name: training_zones_id_seq; Type: SEQUENCE; Schema: public; Owner: -
--

CREATE SEQUENCE public.training_zones_id_seq
    AS integer
    START WITH 1
    INCREMENT BY 1
    NO MINVALUE
    NO MAXVALUE
    CACHE 1;


--
-- Name: training_zones_id_seq; Type: SEQUENCE OWNED BY; Schema: public; Owner: -
--

ALTER SEQUENCE public.training_zones_id_seq OWNED BY public.training_zones.id;


--
-- Name: users; Type: TABLE; Schema: public; Owner: -
--

CREATE TABLE public.users (
    athlete_id bigint NOT NULL,
    firstname text,
    lastname text,
    refresh_token text,
    access_token text,
    expires_at timestamp without time zone,
    updated_at timestamp without time zone DEFAULT now(),
    manual_ftp integer,
    detected_ftp integer,
    manual_max_hr integer,
    detected_max_hr integer,
    ftp_source_strava_id bigint,
    ftp_detected_at timestamp without time zone,
    hr_source_strava_id bigint,
    hr_detected_at timestamp without time zone,
    weight double precision,
    manual_ftp_updated_at timestamp without time zone,
    manual_max_hr_updated_at timestamp without time zone,
    history_summaries_synced boolean DEFAULT false,
    manual_lthr integer,
    detected_lthr integer,
    lthr_source_strava_id bigint,
    lthr_detected_at timestamp without time zone,
    manual_lthr_updated_at timestamp without time zone
);


--
-- Name: COLUMN users.refresh_token; Type: COMMENT; Schema: public; Owner: -
--

COMMENT ON COLUMN public.users.refresh_token IS 'Permanent token used to generate new access tokens';


--
-- Name: activity_streams id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_streams ALTER COLUMN id SET DEFAULT nextval('public.activity_streams_id_seq'::regclass);


--
-- Name: coach_advice id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.coach_advice ALTER COLUMN id SET DEFAULT nextval('public.coach_advice_id_seq'::regclass);


--
-- Name: training_zones id; Type: DEFAULT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.training_zones ALTER COLUMN id SET DEFAULT nextval('public.training_zones_id_seq'::regclass);


--
-- Name: activities activities_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activities
    ADD CONSTRAINT activities_pkey PRIMARY KEY (strava_id);


--
-- Name: activity_analytics activity_analytics_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_analytics
    ADD CONSTRAINT activity_analytics_pkey PRIMARY KEY (strava_id);


--
-- Name: activity_classification_meta activity_classification_meta_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_classification_meta
    ADD CONSTRAINT activity_classification_meta_pkey PRIMARY KEY (slug);


--
-- Name: activity_laps activity_laps_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_laps
    ADD CONSTRAINT activity_laps_pkey PRIMARY KEY (lap_id);


--
-- Name: activity_streams activity_streams_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_streams
    ADD CONSTRAINT activity_streams_pkey PRIMARY KEY (id);


--
-- Name: activity_streams activity_streams_strava_id_key; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_streams
    ADD CONSTRAINT activity_streams_strava_id_key UNIQUE (strava_id);


--
-- Name: athlete_daily_metrics athlete_daily_metrics_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.athlete_daily_metrics
    ADD CONSTRAINT athlete_daily_metrics_pkey PRIMARY KEY (athlete_id, date);


--
-- Name: coach_advice coach_advice_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.coach_advice
    ADD CONSTRAINT coach_advice_pkey PRIMARY KEY (id);


--
-- Name: training_zones training_zones_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.training_zones
    ADD CONSTRAINT training_zones_pkey PRIMARY KEY (id);


--
-- Name: users users_pkey; Type: CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.users
    ADD CONSTRAINT users_pkey PRIMARY KEY (athlete_id);


--
-- Name: idx_activities_resource_state; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_activities_resource_state ON public.activities USING btree (resource_state);


--
-- Name: idx_activity_streams_strava_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_activity_streams_strava_id ON public.activity_streams USING btree (strava_id);


--
-- Name: idx_coach_advice_athlete_strava; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_coach_advice_athlete_strava ON public.coach_advice USING btree (athlete_id, strava_id);


--
-- Name: idx_laps_strava_id; Type: INDEX; Schema: public; Owner: -
--

CREATE INDEX idx_laps_strava_id ON public.activity_laps USING btree (strava_id);


--
-- Name: activity_laps update_activity_laps_updated_at; Type: TRIGGER; Schema: public; Owner: -
--

CREATE TRIGGER update_activity_laps_updated_at BEFORE UPDATE ON public.activity_laps FOR EACH ROW EXECUTE FUNCTION public.update_updated_at_column();


--
-- Name: activities activities_athlete_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activities
    ADD CONSTRAINT activities_athlete_id_fkey FOREIGN KEY (athlete_id) REFERENCES public.users(athlete_id);


--
-- Name: activity_analytics activity_analytics_strava_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_analytics
    ADD CONSTRAINT activity_analytics_strava_id_fkey FOREIGN KEY (strava_id) REFERENCES public.activities(strava_id) ON DELETE CASCADE;


--
-- Name: activity_laps activity_laps_strava_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_laps
    ADD CONSTRAINT activity_laps_strava_id_fkey FOREIGN KEY (strava_id) REFERENCES public.activities(strava_id) ON DELETE CASCADE;


--
-- Name: activity_streams activity_streams_strava_id_fkey; Type: FK CONSTRAINT; Schema: public; Owner: -
--

ALTER TABLE ONLY public.activity_streams
    ADD CONSTRAINT activity_streams_strava_id_fkey FOREIGN KEY (strava_id) REFERENCES public.activities(strava_id) ON DELETE CASCADE;


--
-- PostgreSQL database dump complete
--

