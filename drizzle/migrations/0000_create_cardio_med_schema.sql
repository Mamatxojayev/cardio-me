CREATE TABLE public.doctors (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE,
  full_name text NOT NULL,
  specialty_key text NOT NULL,
  specialty_uz text NOT NULL,
  specialty_ru text NOT NULL,
  specialty_en text NOT NULL,
  bio_uz text NOT NULL DEFAULT '',
  bio_ru text NOT NULL DEFAULT '',
  bio_en text NOT NULL DEFAULT '',
  clinic text NOT NULL DEFAULT '',
  experience_years integer NOT NULL DEFAULT 0,
  consultation_price integer NOT NULL DEFAULT 0,
  work_hours text NOT NULL DEFAULT '',
  is_active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.services (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  slug text NOT NULL UNIQUE,
  category text NOT NULL CHECK (category IN ('mrt','kt','uzi','lab','cardio')),
  name_uz text NOT NULL,
  name_ru text NOT NULL,
  name_en text NOT NULL,
  description_uz text NOT NULL DEFAULT '',
  description_ru text NOT NULL DEFAULT '',
  description_en text NOT NULL DEFAULT '',
  price integer NOT NULL DEFAULT 0,
  duration_min integer NOT NULL DEFAULT 0,
  is_active boolean NOT NULL DEFAULT true,
  sort_order integer NOT NULL DEFAULT 0,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.profiles (
  id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  full_name text NOT NULL DEFAULT '',
  phone text NOT NULL DEFAULT '',
  birth_date date,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

CREATE TABLE public.appointments (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  user_id uuid NOT NULL,
  doctor_id uuid REFERENCES public.doctors(id) ON DELETE RESTRICT,
  service_id uuid REFERENCES public.services(id) ON DELETE RESTRICT,
  appointment_date date NOT NULL,
  appointment_time text NOT NULL CHECK (appointment_time ~ '^[0-2][0-9]:[0-5][0-9]$'),
  patient_name text NOT NULL CHECK (char_length(patient_name) BETWEEN 1 AND 100),
  patient_phone text NOT NULL CHECK (char_length(patient_phone) BETWEEN 5 AND 20),
  note text NOT NULL DEFAULT '' CHECK (char_length(note) <= 500),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','confirmed','cancelled')),
  created_at timestamptz NOT NULL DEFAULT now(),
  CONSTRAINT appointments_one_target CHECK ((doctor_id IS NOT NULL) <> (service_id IS NOT NULL))
);

CREATE INDEX appointments_user_created_idx ON public.appointments (user_id, created_at DESC);
CREATE INDEX appointments_service_id_idx ON public.appointments (service_id);
-- One patient per doctor slot; cancelled visits free the slot again.
CREATE UNIQUE INDEX appointments_doctor_slot_uidx
  ON public.appointments (doctor_id, appointment_date, appointment_time)
  WHERE doctor_id IS NOT NULL AND status <> 'cancelled';

GRANT SELECT ON public.doctors, public.services TO anon, authenticated;
GRANT ALL ON public.doctors, public.services TO service_role;
GRANT SELECT, INSERT, UPDATE ON public.profiles TO authenticated;
GRANT ALL ON public.profiles TO service_role;
GRANT SELECT, INSERT ON public.appointments TO authenticated;
GRANT ALL ON public.appointments TO service_role;

ALTER TABLE public.doctors ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.services ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.appointments ENABLE ROW LEVEL SECURITY;

CREATE POLICY "Anyone can read active doctors" ON public.doctors
  FOR SELECT TO anon, authenticated USING (is_active);
CREATE POLICY "Anyone can read active services" ON public.services
  FOR SELECT TO anon, authenticated USING (is_active);

CREATE POLICY "Users read own profile" ON public.profiles
  FOR SELECT TO authenticated USING (id = (select auth.uid()));
CREATE POLICY "Users create own profile" ON public.profiles
  FOR INSERT TO authenticated WITH CHECK (id = (select auth.uid()));
CREATE POLICY "Users update own profile" ON public.profiles
  FOR UPDATE TO authenticated USING (id = (select auth.uid())) WITH CHECK (id = (select auth.uid()));

CREATE POLICY "Users read own appointments" ON public.appointments
  FOR SELECT TO authenticated USING (user_id = (select auth.uid()));
CREATE POLICY "Users create own pending appointments" ON public.appointments
  FOR INSERT TO authenticated WITH CHECK (user_id = (select auth.uid()) AND status = 'pending');

-- Visits cannot be booked for a day that has already passed (Tashkent time).
CREATE FUNCTION public.appointments_check_date() RETURNS trigger
LANGUAGE plpgsql SET search_path = public AS $$
BEGIN
  IF NEW.appointment_date < (now() AT TIME ZONE 'Asia/Tashkent')::date THEN
    RAISE EXCEPTION 'appointment_date_in_past' USING ERRCODE = '22007';
  END IF;
  RETURN NEW;
END $$;

CREATE TRIGGER appointments_check_date_trg
  BEFORE INSERT ON public.appointments
  FOR EACH ROW EXECUTE FUNCTION public.appointments_check_date();

-- Patients may only cancel their own visit; they cannot confirm or edit it.
CREATE FUNCTION public.cancel_appointment(_id uuid) RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  UPDATE public.appointments
     SET status = 'cancelled'
   WHERE id = _id AND user_id = auth.uid() AND status <> 'cancelled';
  IF NOT FOUND THEN
    RAISE EXCEPTION 'appointment_not_found' USING ERRCODE = 'P0002';
  END IF;
END $$;

REVOKE EXECUTE ON FUNCTION public.cancel_appointment(uuid) FROM public, anon;
GRANT EXECUTE ON FUNCTION public.cancel_appointment(uuid) TO authenticated, service_role;

INSERT INTO public.doctors (slug, full_name, specialty_key, specialty_uz, specialty_ru, specialty_en, bio_uz, bio_ru, bio_en, clinic, experience_years, consultation_price, work_hours, sort_order) VALUES
 ('dilnoza-karimova','Dilnoza Karimova','cardiology','Kardiolog','Кардиолог','Cardiologist','Yurak-qon tomir kasalliklarini tashxislash va davolash bo‘yicha mutaxassis.','Специалист по диагностике и лечению сердечно-сосудистых заболеваний.','Specialist in diagnosing and treating cardiovascular conditions.','Markaziy klinika',14,180000,'09:00–17:00',1),
 ('jasur-rahimov','Jasur Rahimov','cardiac_surgery','Kardiojarroh','Кардиохирург','Cardiac surgeon','Yurak jarrohligi va operatsiyadan keyingi kuzatuv bo‘yicha maslahat beradi.','Консультирует по вопросам кардиохирургии и послеоперационного наблюдения.','Consults on cardiac surgery and post-operative follow-up.','Markaziy klinika',19,250000,'10:00–16:00',2),
 ('malika-yusupova','Malika Yusupova','ultrasound','UZI shifokori','Врач УЗИ','Ultrasound specialist','Yurak va qon tomirlar ultratovush tekshiruvlarini o‘tkazadi.','Проводит ультразвуковые исследования сердца и сосудов.','Performs ultrasound examinations of the heart and vessels.','Diagnostika markazi',9,150000,'09:00–15:00',3),
 ('bobur-tursunov','Bobur Tursunov','radiology','Radiolog','Радиолог','Radiologist','MRT va KT tekshiruvlari natijalarini tahlil qiladi va xulosa beradi.','Анализирует результаты МРТ и КТ и даёт заключение.','Reads MRI and CT scans and provides reports.','Diagnostika markazi',12,160000,'09:00–17:00',4),
 ('nodira-saidova','Nodira Saidova','therapy','Terapevt','Терапевт','General practitioner','Umumiy ko‘rik o‘tkazadi va kerakli mutaxassisga yo‘naltiradi.','Проводит общий осмотр и направляет к нужному специалисту.','Provides general check-ups and refers to the right specialist.','Oilaviy poliklinika',16,120000,'09:00–17:00',5),
 ('sardor-aliyev','Sardor Aliyev','neurology','Nevrolog','Невролог','Neurologist','Asab tizimi kasalliklari bo‘yicha maslahat va davolash.','Консультации и лечение заболеваний нервной системы.','Consultation and treatment for nervous system conditions.','Oilaviy poliklinika',11,150000,'14:00–17:00',6);

INSERT INTO public.services (slug, category, name_uz, name_ru, name_en, description_uz, description_ru, description_en, price, duration_min, sort_order) VALUES
 ('bosh-miya-mrt','mrt','Bosh miya MRT','МРТ головного мозга','Brain MRI','Bosh miya tuzilmalarini batafsil tekshirish.','Детальное исследование структур головного мозга.','Detailed imaging of brain structures.',450000,30,1),
 ('umurtqa-mrt','mrt','Umurtqa pog‘onasi MRT','МРТ позвоночника','Spine MRI','Umurtqa pog‘onasining bir bo‘limini tekshirish.','Исследование одного отдела позвоночника.','Imaging of one section of the spine.',480000,40,2),
 ('yurak-mrt','mrt','Yurak MRT','МРТ сердца','Cardiac MRI','Yurak mushagi va kameralarini batafsil baholash.','Детальная оценка сердечной мышцы и камер сердца.','Detailed assessment of the heart muscle and chambers.',900000,60,3),
 ('kokrak-kt','kt','Ko‘krak qafasi KT','КТ грудной клетки','Chest CT','O‘pka va ko‘krak qafasi a’zolarini tekshirish.','Исследование лёгких и органов грудной клетки.','Imaging of the lungs and chest organs.',400000,20,1),
 ('koronar-kt','kt','Koronar KT-angiografiya','КТ-коронарография','Coronary CT angiography','Yurak toj tomirlari holatini baholash.','Оценка состояния коронарных артерий.','Assessment of the coronary arteries.',1200000,30,2),
 ('exokg','uzi','ExoKG (yurak UZI)','ЭхоКГ (УЗИ сердца)','Echocardiography','Yurak tuzilishi va faoliyatini ultratovush bilan baholash.','Ультразвуковая оценка строения и работы сердца.','Ultrasound assessment of the heart’s structure and function.',180000,30,1),
 ('qorin-uzi','uzi','Qorin bo‘shlig‘i UZI','УЗИ брюшной полости','Abdominal ultrasound','Qorin bo‘shlig‘i a’zolarini ultratovush bilan tekshirish.','Ультразвуковое исследование органов брюшной полости.','Ultrasound examination of the abdominal organs.',120000,20,2),
 ('doppler','uzi','Qon tomirlar dopplerografiyasi','Допплерография сосудов','Vascular Doppler ultrasound','Qon tomirlardagi qon oqimini baholash.','Оценка кровотока в сосудах.','Assessment of blood flow in the vessels.',160000,30,3),
 ('umumiy-qon','lab','Umumiy qon tahlili','Общий анализ крови','Complete blood count','Qonning asosiy ko‘rsatkichlarini aniqlash.','Определение основных показателей крови.','Measures the main blood indicators.',45000,10,1),
 ('lipid-profil','lab','Lipid profili','Липидный профиль','Lipid profile','Xolesterin va uning fraksiyalarini aniqlash.','Определение холестерина и его фракций.','Measures cholesterol and its fractions.',90000,10,2),
 ('troponin','lab','Troponin tahlili','Анализ на тропонин','Troponin test','Yurak mushagi shikastlanishi ko‘rsatkichi.','Показатель повреждения сердечной мышцы.','A marker of heart muscle injury.',110000,10,3),
 ('ekg','cardio','EKG','ЭКГ','ECG','Yurak elektr faolligini qayd etish.','Запись электрической активности сердца.','Records the heart’s electrical activity.',60000,15,1),
 ('xolter','cardio','Xolter monitoringi (24 soat)','Холтеровское мониторирование (24 часа)','Holter monitoring (24 hours)','Yurak ritmini bir sutka davomida kuzatish; qurilmani o‘rnatish vaqti ko‘rsatilgan.','Суточное наблюдение за ритмом сердца; указано время установки прибора.','Heart rhythm monitoring over a day; the time shown is for fitting the device.',300000,20,2);