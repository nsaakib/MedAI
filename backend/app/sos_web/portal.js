'use strict';
// Med.ai ambulance partner portal. Every state shown here comes from the backend;
// nothing is assumed, simulated or filled in on the client.
const get = id => document.getElementById(id);

/* ---------- Language (Bangla first) ---------- */
const TEXT = {
  bn: {
    skip:'মূল অংশে যান', brandSub:'অ্যাম্বুলেন্স পার্টনার পোর্টাল', call999:'৯৯৯-এ কল করুন', privacy:'গোপনীয়তা নীতি',
    signInTitle:'কর্মী ও চালকের সাইন-ইন', signInHelp:'অপারেটর ইমেইল দিয়ে, চালক মোবাইল নম্বর দিয়ে সাইন-ইন করবেন।',
    loginId:'ইমেইল বা মোবাইল নম্বর', password:'পাসওয়ার্ড', signIn:'সাইন-ইন', registerOrg:'নতুন প্রতিষ্ঠান নিবন্ধন',
    signupTitle:'পার্টনার প্রতিষ্ঠান নিবন্ধন', signupHelp:'জরুরি অনুরোধ পাওয়ার আগে Med.ai প্রতিটি প্রতিষ্ঠান যাচাই করে।',
    signupSandbox:'লোকাল স্যান্ডবক্স: কাল্পনিক তথ্য ও example.test ইমেইল ব্যবহার করুন। কোনো আসল অ্যাম্বুলেন্স বা SMS নেই।',
    fullName:'আপনার পূর্ণ নাম', email:'ইমেইল', newPassword:'পাসওয়ার্ড (কমপক্ষে ১০ অক্ষর)', orgName:'প্রতিষ্ঠানের নাম',
    dispatchAddress:'ডিসপ্যাচ ঠিকানা', opsPhone:'অপারেশন ফোন', lat:'অক্ষাংশ (Latitude)', lng:'দ্রাঘিমাংশ (Longitude)',
    useLocation:'এই ডিভাইসের অবস্থান ব্যবহার করুন', submitRegistration:'নিবন্ধন জমা দিন', backToSignIn:'সাইন-ইনে ফিরে যান',
    setPasswordTitle:'নিজের পাসওয়ার্ড ঠিক করুন', setPasswordHelp:'আপনি এককালীন পাসওয়ার্ড দিয়ে ঢুকেছেন। ট্রিপ নেওয়ার আগে নতুন পাসওয়ার্ড দিন।',
    oneTimePassword:'এককালীন পাসওয়ার্ড', savePassword:'পাসওয়ার্ড সংরক্ষণ', refresh:'রিফ্রেশ', signOut:'সাইন-আউট',
    searchPlaceholder:'অনুরোধ, অ্যাম্বুলেন্স বা চালক খুঁজুন…', langOther:'English',
    gOverview:'ওভারভিউ', gDispatch:'ডিসপ্যাচ', gManagement:'ব্যবস্থাপনা', gDriver:'চালক',
    vDashboard:'ড্যাশবোর্ড', vRequests:'জরুরি অনুরোধ', vHistory:'ইতিহাস', vAmbulances:'অ্যাম্বুলেন্স', vDrivers:'চালক',
    vOrganization:'প্রতিষ্ঠান', vTrips:'আমার ট্রিপ', vLocation:'অবস্থান শেয়ার',
    morning:'শুভ সকাল', afternoon:'শুভ অপরাহ্ন', evening:'শুভ সন্ধ্যা', night:'শুভ রাত্রি',
    roleOperator:'অপারেটর', roleDriver:'চালক', verified:'যাচাইকৃত', sandbox:'স্যান্ডবক্স',
    intakeOn:'লাইভ অনুরোধ গ্রহণ চালু', intakeOff:'লাইভ অনুরোধ গ্রহণ বন্ধ',
    intakeOffHelp:'রোগীকে বলবেন না যে গাড়ি পাঠানো হয়েছে।', intakeOnHelp:'নতুন অনুরোধ এলে এখানে ও ঘণ্টায় দেখা যাবে।',
    viewRequests:'অনুরোধ দেখুন', fleetReady:'প্রস্তুত বহর', fleetReadyHelp:(a,n)=>`${n}টি অ্যাম্বুলেন্সের মধ্যে ${a}টি প্রস্তুত`,
    mAwaitOp:'অপারেটরের অপেক্ষায়', mAwaitDriver:'চালকের অপেক্ষায়', mActive:'চলমান ট্রিপ', mAvailable:'প্রস্তুত অ্যাম্বুলেন্স',
    connected:t=>'সংযুক্ত · '+t, stale:'হালনাগাদ নেই', staleMsg:'আপডেট পাওয়া যাচ্ছে না। দেখানো তথ্য পুরনো হতে পারে। ',
    sessionExpired:'সেশন শেষ। আবার সাইন-ইন করুন।', signedOut:'সাইন-আউট হয়েছে।',
    sandboxNotice:'স্যান্ডবক্স · লাইভ ডিসপ্যাচ বা SMS নেই।', sandboxGate:'স্যান্ডবক্স · টেস্ট পার্টনার দিয়ে ঢুকুন বা নিবন্ধন করুন। লাইভ ডিসপ্যাচ বা SMS নেই।',
    settingsFailed:'ডিসপ্যাচ সেটিংস লোড হয়নি। ', pending:id=>'আপনার নিবন্ধন যাচাইয়ের অপেক্ষায়। প্রতিষ্ঠান আইডি: '+id,
    registerPrompt:'সাইন-ইন হয়েছে। পার্টনার হতে আপনার প্রতিষ্ঠান নিবন্ধন করুন।', emailExists:' এই ইমেইল আগে থেকে থাকলে প্রথমে সাইন-ইন করুন।',
    opsMap:'অপারেশন ম্যাপ', mapEmpty:'পিকআপসহ সক্রিয় অনুরোধ এখানে দেখা যাবে।', queueTitle:n=>`জরুরি সারি · ${n}টি সক্রিয়`,
    historyTitle:'সাম্প্রতিক ডিসপ্যাচ ইতিহাস', noMatch:'খোঁজার সাথে কিছু মেলেনি।', noHistory:'সাম্প্রতিক বন্ধ অনুরোধ নেই।', noActive:'কোনো সক্রিয় অনুরোধ নেই।',
    request:'অনুরোধ', patientContact:'রোগীর যোগাযোগ', emergency:'জরুরি অবস্থা', address:'ঠিকানা / ল্যান্ডমার্ক', useCoords:'কোঅর্ডিনেট দেখুন',
    location:'অবস্থান', note:'ঘটনার বিবরণ', equipment:'প্রয়োজনীয় সরঞ্জাম', category:'ধরন', destination:'গন্তব্য হাসপাতাল',
    driverRejection:'চালকের প্রত্যাখ্যানের কারণ', notSupplied:'দেওয়া হয়নি', notSpecified:'উল্লেখ নেই', notRecorded:'রেকর্ড নেই',
    showOnMap:'ম্যাপে দেখুন', driverTimeout:'আগের চালক সাড়া দেননি। অন্য প্রস্তুত গাড়ি নিশ্চিত করুন।',
    ambulance:'অ্যাম্বুলেন্স', sms:'SMS', phoneFallback:'চালকের ফোন (বিকল্প)', withdraw:'অফার তুলে নিয়ে পুনরায় দিন',
    withdrawConfirm:'এই চালকের অফার তুলে নেবেন? আগের গাড়িটি অফলাইন হয়ে যাবে।', approveBest:'অনুমোদন করে সেরা চালককে জানান',
    suggested:'প্রস্তাবিত গাড়ি (মিল, GPS-এর সতেজতা, দূরত্ব)', noGps:'সাম্প্রতিক GPS নেই', straightKm:k=>k+' কিমি সরলরেখায়',
    reserve:id=>'সংরক্ষণ: '+id, reserveConfirm:'এই অ্যাম্বুলেন্স সংরক্ষণ করে চালকের সম্মতি চাইবেন?',
    reserveSelected:'নির্বাচিত গাড়ি সংরক্ষণ', chooseVehicle:'যেকোনো উপযুক্ত প্রস্তুত অ্যাম্বুলেন্স বাছুন',
    noSuitable:'এখন কোনো উপযুক্ত অ্যাম্বুলেন্স প্রস্তুত নেই। ডিসপ্যাচ নিশ্চিত করবেন না।', decline:'এই অনুরোধ প্রত্যাখ্যান',
    declineConfirm:'এই কেন্দ্রের অনুরোধ প্রত্যাখ্যান করবেন? রোগী অনুমতি দিলে Med.ai অন্য পার্টনার খুঁজবে।',
    confirmCancel:'চালককে জানিয়ে বাতিল নিশ্চিত করুন', confirmCancelQ:'চালককে জানানো হয়েছে? এতে গাড়িটি অফলাইন হবে।',
    audit:'ডিসপ্যাচ অডিট',
    apTitle:'অটোপাইলট', apOpenSettings:'অটোপাইলট সেটিংস',
    apMode:{off:'বন্ধ',backup:'ব্যাকআপ',full:'পুরো অটো'},
    apModeHelp:{off:'আপনি নিজে সব অনুরোধে গাড়ি দেন। অটোপাইলট কিছু করে না।',
      backup:'আপনি সময়মতো সাড়া না দিলে অটোপাইলট নিয়ম মেনে সেরা গাড়ি দেয়। শুরু করার জন্য সবচেয়ে নিরাপদ।',
      full:'অনুরোধ আসামাত্র অটোপাইলট গাড়ি দেয়। কঠিন ক্ষেত্রগুলো তবুও আপনার কাছে আসে।'},
    apFullConfirm:'পুরো অটো চালু করবেন? অনুরোধ আসামাত্র অটোপাইলট নিজে গাড়ি সংরক্ষণ করবে।',
    apWaitLabel:'অপারেটর সাড়া না দিলে অটোপাইলট দেবে', apSeconds:n=>`${n} সেকেন্ড পর`,
    apMaxKm:'সর্বোচ্চ দূরত্ব', apKm:n=>`${n} কিমি`,
    apRulesTitle:'বাছাইয়ের নিয়ম (এই ক্রমে)',
    apRules:['যে ধরন চাওয়া হয়েছে, ঠিক সেটাই। উচ্চতর (দামি) ধরন কখনো নিজে দেয় না।','যা যা সরঞ্জাম চাওয়া হয়েছে, সব থাকতে হবে।',
      'চালক ডিউটিতে আছেন আর গত ২ মিনিটে অবস্থান পাঠিয়েছেন।','রাস্তায় সবচেয়ে কাছের গাড়ি (কিমি)। রাস্তার হিসাব না পেলে সরাসরি দূরত্ব, আর খাতায় তা লেখা থাকে।',
      'চালক না নিলে বা সময় পেরোলে তালিকার পরের গাড়ি।'],
    apHumanTitle:'সবসময় মানুষ সিদ্ধান্ত নেবে',
    apHuman:['শুধু উচ্চতর ধরন খালি (ভাড়া বেশি, রোগীর সম্মতি লাগে)','কোনো উপযুক্ত গাড়ি খালি নেই, বা সব সর্বোচ্চ দূরত্বের বাইরে','রোগী বাতিল করতে চান','দুইজন চালক পরপর নেননি'],
    apFree:'খরচ ৳০: অটোপাইলট এই সার্ভারে নির্দিষ্ট নিয়মে চলে। রোগীর তথ্য কোনো AI সেবায় যায় না। কোথাও মিনিট দেখানো হয় না, শুধু কিমি।',
    apSaved:'অটোপাইলট সেটিংস সংরক্ষিত।',
    apWillAct:s=>`আপনি না নিলে অটোপাইলট ${s} সেকেন্ডে সেরা গাড়ি দেবে`, apActingNow:'অটোপাইলট গাড়ি বাছছে…',
    apTakeOver:'আমি নিজে নেব',
    apHeld:{operator:'আপনি নিজে নিয়েছেন: অটোপাইলট এই অনুরোধে কিছু করবে না।',
      upgrade:'আপনার সিদ্ধান্ত দরকার: শুধু উচ্চতর ধরন খালি। রোগীকে ফোন করে ভাড়া নিশ্চিত করুন।',
      none:'আপনার সিদ্ধান্ত দরকার: তাজা অবস্থানসহ কোনো উপযুক্ত গাড়ি খালি নেই।',
      too_far:'আপনার সিদ্ধান্ত দরকার: উপযুক্ত গাড়ি সর্বোচ্চ দূরত্বের বাইরে।',
      rejections:'আপনার সিদ্ধান্ত দরকার: দুইজন চালক পরপর নেননি।'},
    apLogTitle:'অটোপাইলটের খাতা',
    apLogAssigned:(v,km,road)=>`${v} দিয়েছে · ${km} কিমি ${road ? 'রাস্তায়' : 'সরাসরি (রাস্তার হিসাব পাওয়া যায়নি)'}`,
    apLogOthers:'অন্য বিকল্প', apLogHuman:'আপনার কাছে পাঠিয়েছে',
    apToday:(a,h)=>`আজ: ${a}টি নিজে দিয়েছে · ${h}টি আপনার কাছে পাঠিয়েছে`, secondsLeft:s=>`সাড়া দিতে ${s} সেকেন্ড বাকি`, windowEnded:'সাড়া দেওয়ার সময় শেষ',
    confirm:'নিশ্চিত', cancel:'বাতিল', close:'বন্ধ', ok:'ঠিক আছে',
    resetMap:'ম্যাপ রিসেট', openPickup:'পিকআপের দিকনির্দেশ খুলুন', openHospital:'হাসপাতালের দিকনির্দেশ খুলুন',
    relativeMap:'আপেক্ষিক GPS ম্যাপ · টেনে বা স্ক্রল করে দেখুন। রাস্তার সময় (ETA) নয়।', pickup:'পিকআপ', hospital:'হাসপাতাল',
    zoomIn:'জুম ইন', zoomOut:'জুম আউট', streetMapLabel:'রাস্তার ম্যাপ। তীর-কী দিয়ে সরান।',
    locTitle:'অবস্থান শেয়ার', locStart:'গাড়ির অবস্থান শেয়ার করুন', locStop:'শেয়ার বন্ধ করুন',
    locHelp:'এই পেজ খোলা রাখুন ও ফোন আনলক রাখুন। ব্রাউজার পেছনে গেলে শেয়ার থেমে যেতে পারে।',
    locOff:'অবস্থান শেয়ার বন্ধ।', locWaiting:'প্রথম GPS ফিক্সের অপেক্ষা।', locShared:t=>'অবস্থান শেয়ার হয়েছে '+t+'-এ।',
    locDenied:'অবস্থানের অনুমতি নেই। ব্রাউজারে অনুমতি দিন।', locNoFix:'নতুন GPS ফিক্স পাওয়া যায়নি।',
    locHttps:'চালকের ফোনে পোর্টালটি HTTPS দিয়ে খুলুন।', offerExpired:'লিংকের অফারটির মেয়াদ শেষ বা পাওয়া যাচ্ছে না।',
    noJobs:'কোনো সক্রিয় অ্যাসাইনমেন্ট নেই।', accept:'অ্যাসাইনমেন্ট গ্রহণ', rejectReason:'প্রত্যাখ্যানের কারণ',
    reject:'প্রত্যাখ্যান করে অপারেটরকে ফেরত দিন', enterReason:'একটি কারণ লিখুন।', enRoute:'রওনা দিয়েছি',
    arrivedBtn:'রোগীর কাছে পৌঁছেছি', onboardBtn:'রোগী গাড়িতে উঠেছেন', completeBtn:'ট্রিপ সম্পন্ন',
    cancelPending:'অন্য অ্যাসাইনমেন্ট নেওয়ার আগে অপারেটরের সাথে কথা বলে বাতিল নিশ্চিত করুন।',
    addAmbulance:'অ্যাম্বুলেন্স যোগ করুন', editAmbulance:'অ্যাম্বুলেন্স সম্পাদনা', registration:'রেজিস্ট্রেশন নম্বর',
    driver:'চালক', notes:'নোট (ঐচ্ছিক)', save:'সংরক্ষণ', chooseDriver:'চালক বাছুন', noFreeDriver:'গাড়িবিহীন সক্রিয় চালক নেই। আগে চালক যোগ করুন।',
    vehicleHelp:'নতুন গাড়ি অফলাইন থাকে। "প্রস্তুত" করার পর চালককে অবস্থান শেয়ার চালু রাখতে হবে; ১০ মিনিট কোনো সংকেত না এলে গাড়িটি নিজে থেকে অফলাইন হয়ে যায়।', edit:'সম্পাদনা', status:'অবস্থা',
    gps:'GPS', noFix:'সাম্প্রতিক ফিক্স নেই', availability:'প্রাপ্যতা', update:'হালনাগাদ', noVehicles:'কোনো অ্যাম্বুলেন্স নেই।',
    addDriver:'চালক যোগ করুন', driverName:'চালকের নাম', mobile:'মোবাইল নম্বর', vehicle:'গাড়ি', actions:'কাজ',
    active:'সক্রিয়', inactive:'নিষ্ক্রিয়', pwPending:'পাসওয়ার্ড বদলানো বাকি', resetPw:'পাসওয়ার্ড রিসেট', deactivate:'নিষ্ক্রিয় করুন',
    activate:'সক্রিয় করুন', noDrivers:'কোনো চালক নেই।', driverCreated:'চালকের লগইন তৈরি হয়েছে',
    oneTimeShown:'এই এককালীন পাসওয়ার্ড শুধু একবার দেখানো হচ্ছে। এখনই চালককে নিরাপদে দিন; প্রথম লগইনে তিনি নতুন পাসওয়ার্ড দেবেন।',
    loginLabel:'লগইন (মোবাইল)', resetConfirm:'নতুন এককালীন পাসওয়ার্ড তৈরি করবেন? চালক সাইন-আউট হয়ে যাবেন।',
    deactivateConfirm:'এই চালককে নিষ্ক্রিয় করবেন? তাঁর গাড়ি অফলাইন হবে ও তিনি সাইন-আউট হবেন।', activateConfirm:'এই চালককে আবার সক্রিয় করবেন?',
    orgProfile:'প্রতিষ্ঠানের প্রোফাইল', orgId:'প্রতিষ্ঠান আইডি', drivers:'চালক', vehicles:'অ্যাম্বুলেন্স', saved:'সংরক্ষিত হয়েছে।',
    profileHelp:'এই ঠিকানা ও অবস্থান কাছের রোগী খুঁজতে ব্যবহার হয়। পরিবর্তন অডিট লগে থাকে।',
    passwordSaved:'পাসওয়ার্ড সংরক্ষিত হয়েছে।', locationFailed:'অবস্থান পাওয়া যায়নি। হাতে লিখুন।', sandboxDriver:'স্যান্ডবক্স চালকের লগইন',
    notFoundView:'কিছু পাওয়া যায়নি।', loading:'লোড হচ্ছে…',
    roadKm:k=>`রাস্তায় ${k} কিমি`, gpsAge:s=>`GPS ${s} সেকেন্ড আগে`,
    upgradesTitle:'উচ্চতর ধরনের গাড়ি (ICU) · ভাড়া বেশি হতে পারে', reserveUpgrade:id=>'উচ্চতর গাড়ি সংরক্ষণ: '+id,
    upgradeConfirm:'রোগী বেসিক অ্যাম্বুলেন্স চেয়েছেন। ICU অ্যাম্বুলেন্সের ভাড়া বেশি হতে পারে। রোগীর সাথে ফোনে ভাড়া নিশ্চিত করেছেন?',
    onlyUpgrades:'অনুরোধকৃত ধরনের কোনো গাড়ি প্রস্তুত নেই। উচ্চতর ধরনের গাড়ি শুধু রোগীর সম্মতিতে দিন।', higherCategory:'উচ্চতর ধরন',
    signalAgo:m=>m<1?'এইমাত্র সংকেত':`শেষ সংকেত ${m} মিনিট আগে`, autoOffline:'সংকেত নেই · স্বয়ংক্রিয় অফলাইন',
    soundOn:'সতর্ক শব্দ চালু (বন্ধ করতে চাপুন)', soundOff:'সতর্ক শব্দ বন্ধ (চালু করতে চাপুন)',
    notifyEnable:'ডেস্কটপ নোটিফিকেশন চালু করুন', notifyOn:'ডেস্কটপ নোটিফিকেশন চালু', notifyBlocked:'ব্রাউজারে নোটিফিকেশন বন্ধ করা আছে। ব্রাউজারের সেটিংস থেকে চালু করুন।',
    notifyTitle:'Med.ai: নতুন জরুরি অনুরোধ', notifyBody:'পোর্টাল খুলে অনুরোধটি দেখুন।', titleAlert:n=>`(${n}) নতুন জরুরি অনুরোধ`,
    alertBanner:n=>`${n}টি নতুন জরুরি অনুরোধ! সতর্ক সংকেত থামাতে অনুরোধের তালিকায় একবার ক্লিক করুন।`,
    alertMuted:'সতর্ক শব্দ বন্ধ আছে।', alertHelp:'নতুন অনুরোধ এলে শব্দ বাজবে, ট্যাবের নাম জ্বলবে এবং (চালু থাকলে) ডেস্কটপ নোটিফিকেশন আসবে। নোটিফিকেশনে রোগীর কোনো তথ্য থাকে না।',
    pushTitle:'এই ফোনে অফার অ্যালার্ট', pushEnable:'অ্যালার্ট চালু করুন', pushOn:'এই ফোনে অ্যালার্ট চালু', pushOff:'অ্যালার্ট বন্ধ করুন',
    pushHelp:'চালু করলে নতুন অফার এলে ব্রাউজার বন্ধ বা ফোন লক থাকলেও নোটিফিকেশন আসবে। এতে রোগীর কোনো তথ্য থাকে না। ইন্টারনেট ও নোটিফিকেশন চালু রাখুন।',
    pushTest:'পরীক্ষা অ্যালার্ট পাঠান', pushTestSent:(n,d)=>`${d}টি ডিভাইসের মধ্যে ${n}টিতে পাঠানো হয়েছে। কয়েক সেকেন্ডের মধ্যে নোটিফিকেশন আসা উচিত।`,
    pushDenied:'এই ব্রাউজারে নোটিফিকেশন বন্ধ করা আছে। ব্রাউজারের সাইট সেটিংস থেকে চালু করুন।',
    pushUnsupported:'এই ব্রাউজারে পুশ অ্যালার্ট কাজ করে না (HTTPS এবং Android-এ Chrome বা Samsung Internet দরকার)। অপারেটর আপনাকে ফোন করবেন।',
    pushNoPermission:'নোটিফিকেশনের অনুমতি দেওয়া হয়নি।', pushLabel:'চালককে অ্যালার্ট',
    pushSt:{queued:'পাঠানো হচ্ছে…',sending:'পাঠানো হচ্ছে…',sent:'চালকের ফোনে পুশ পাঠানো হয়েছে (পৌঁছানো নিশ্চিত নয়)',
      no_device:'চালকের ফোনে অ্যালার্ট চালু নেই · চালককে ফোন করুন',failed:'পুশ পাঠানো যায়নি · চালককে ফোন করুন',closed:'বন্ধ'},
    offerBanner:'নতুন অ্যাম্বুলেন্স অফার! নিচে গ্রহণ বা প্রত্যাখ্যান করুন।', offerTitle:'নতুন অ্যাম্বুলেন্স অফার',
    vFleetMap:'লাইভ ম্যাপ', fleetList:'গাড়ি ও ট্রিপ', liveNow:s=>`লাইভ · ${s} সেকেন্ড আগে`, noLivePosition:'লাইভ অবস্থান নেই',
    noVehicleYet:'এখনো গাড়ি নেই', fleetMapEmpty:'এখন কোনো লাইভ অবস্থান নেই।', fleetListEmpty:'কোনো সক্রিয় ট্রিপ বা ডিউটিতে থাকা গাড়ি নেই।',
    noTiles:'ম্যাপ টাইল চালু নেই।', fleetMapHelp:'শুধু সাম্প্রতিক অবস্থান ম্যাপে দেখানো হয়। পুরনো অবস্থান লাইভ হিসেবে দেখানো হয় না।',
    eq:{oxygen:'অক্সিজেন',stretcher:'স্ট্রেচার',monitor:'কার্ডিয়াক মনিটর',ventilator:'ভেন্টিলেটর',neonatal:'নবজাতক সরঞ্জাম'},
    cat:{basic:'বেসিক',advanced:'অ্যাডভান্সড (ICU)',neonatal:'নবজাতক'},
    em:{accident:'দুর্ঘটনা',unconscious:'অজ্ঞান',breathing:'শ্বাসকষ্ট',chest_pain:'বুকে ব্যথা',injury:'আঘাত',other:'অন্যান্য'},
    st:{autopilot_assigned:'অটোপাইলট গাড়ি দিয়েছে',autopilot_needs_human:'অটোপাইলট অপারেটরের কাছে পাঠিয়েছে',autopilot_operator_took_over:'অপারেটর নিজে নিয়েছেন',queued:'অপারেটরের অপেক্ষায়',awaiting_driver:'সংরক্ষিত · চালকের অপেক্ষায়',dispatched:'চালক গ্রহণ করেছেন',en_route:'পথে আছে',
      arrived:'রোগীর অবস্থানে',onboard:'রোগী গাড়িতে',completed:'সম্পন্ন',cancelled:'বাতিল',cancel_requested:'বাতিলের অপেক্ষায়',
      declined:'প্রত্যাখ্যাত',no_coverage:'নিশ্চিত অ্যাম্বুলেন্স নেই',expired:'মেয়াদ শেষ',available:'প্রস্তুত',offline:'অফলাইন',
      out_of_service:'সেবার বাইরে',busy:'ব্যস্ত',on_the_way:'পথে আছে',at_patient_location:'রোগীর অবস্থানে',
      manual:'চালককে নিজে ফোন করুন',submitted_to_gateway:'SMS গেটওয়েতে পাঠানো (পৌঁছানো নিশ্চিত নয়)'},
  },
  en: {
    skip:'Skip to content', brandSub:'Ambulance partner portal', call999:'Call 999', privacy:'Privacy policy',
    signInTitle:'Staff and driver sign-in', signInHelp:'Operators use their email. Drivers use their mobile number.',
    loginId:'Email or mobile number', password:'Password', signIn:'Sign in', registerOrg:'Register an organization',
    signupTitle:'Register a partner organization', signupHelp:'Med.ai verifies every organization before it can receive emergencies.',
    signupSandbox:'LOCAL SANDBOX: use fictional details and an example.test email. No real ambulances or SMS.',
    fullName:'Your full name', email:'Email', newPassword:'Password (10 characters or more)', orgName:'Organization name',
    dispatchAddress:'Dispatch address', opsPhone:'Operations phone', lat:'Latitude', lng:'Longitude',
    useLocation:"Use this device's location", submitRegistration:'Submit registration', backToSignIn:'Back to sign in',
    setPasswordTitle:'Choose your own password', setPasswordHelp:'You signed in with a one-time password. Choose a new one before you can take trips.',
    oneTimePassword:'One-time password', savePassword:'Save password', refresh:'Refresh', signOut:'Sign out',
    searchPlaceholder:'Search requests, ambulances or drivers…', langOther:'বাংলা',
    gOverview:'Overview', gDispatch:'Dispatch', gManagement:'Management', gDriver:'Driver',
    vDashboard:'Dashboard', vRequests:'Emergency requests', vHistory:'History', vAmbulances:'Ambulances', vDrivers:'Drivers',
    vOrganization:'Organization', vTrips:'My trips', vLocation:'Location sharing',
    morning:'Good morning', afternoon:'Good afternoon', evening:'Good evening', night:'Good night',
    roleOperator:'Operator', roleDriver:'Driver', verified:'Verified', sandbox:'SANDBOX',
    intakeOn:'Live intake on', intakeOff:'Live intake disabled',
    intakeOffHelp:'Do not tell patients a vehicle was dispatched.', intakeOnHelp:'New requests appear here and on the bell.',
    viewRequests:'View requests', fleetReady:'Fleet readiness', fleetReadyHelp:(a,n)=>`${a} of ${n} ambulances available`,
    mAwaitOp:'Awaiting operator', mAwaitDriver:'Awaiting driver', mActive:'Active trips', mAvailable:'Available vehicles',
    connected:t=>'Connected · '+t, stale:'Not updating', staleMsg:'Updates unavailable. Displayed information may be stale. ',
    sessionExpired:'Session expired. Sign in again.', signedOut:'Signed out.',
    sandboxNotice:'SANDBOX · No live dispatch or SMS.', sandboxGate:'SANDBOX · Log in or register a test partner. No live dispatch or SMS.',
    settingsFailed:'Could not load dispatch settings. ', pending:id=>'Your registration is pending verification. Organization ID: '+id,
    registerPrompt:'Signed in. Register your organization to request partner access.', emailExists:' If this email already exists, use Sign in first.',
    opsMap:'Operations map', mapEmpty:'An active request with a pickup will appear here.', queueTitle:n=>`Emergency queue · ${n} active`,
    historyTitle:'Recent dispatch history', noMatch:'No results match your search.', noHistory:'No recent closed requests.', noActive:'No active requests.',
    request:'Request', patientContact:'Patient contact', emergency:'Emergency', address:'Address / landmark', useCoords:'Use coordinates',
    location:'Location', note:'Incident note', equipment:'Requested equipment', category:'Category', destination:'Destination hospital',
    driverRejection:'Driver rejection', notSupplied:'Not supplied', notSpecified:'Not specified', notRecorded:'Not recorded',
    showOnMap:'Show on map', driverTimeout:'Previous driver did not respond. Confirm another available vehicle.',
    ambulance:'Ambulance', sms:'SMS', phoneFallback:'Operator phone fallback', withdraw:'Withdraw offer and reassign',
    withdrawConfirm:'Withdraw this driver offer? The previous vehicle will be marked offline.', approveBest:'Approve and notify best driver',
    suggested:'Suggested vehicles (match, GPS freshness, distance)', noGps:'No fresh GPS', straightKm:k=>k+' km straight-line',
    reserve:id=>'Reserve '+id, reserveConfirm:'Reserve this ambulance and request driver acceptance?',
    reserveSelected:'Reserve selected vehicle', chooseVehicle:'Choose any suitable available ambulance',
    noSuitable:'No suitable ambulance is currently marked available. Do not confirm dispatch.', decline:'Decline this request',
    declineConfirm:"Decline this center's request? Med.ai will look for another matching partner if the patient allowed it.",
    confirmCancel:'Confirm cancellation after contacting driver', confirmCancelQ:'Confirm the driver has been informed? This takes the vehicle offline.',
    audit:'Dispatch audit',
    apTitle:'Autopilot', apOpenSettings:'Autopilot settings',
    apMode:{off:'Off',backup:'Backup',full:'Full auto'},
    apModeHelp:{off:'You assign every request yourself. The autopilot does nothing.',
      backup:'If you do not respond in time, the autopilot assigns the best ambulance by the rules. The safest way to start.',
      full:'The autopilot assigns as soon as a request arrives. Hard cases still come to you.'},
    apFullConfirm:'Turn on full auto? The autopilot will reserve an ambulance as soon as a request arrives.',
    apWaitLabel:'If no operator responds, the autopilot assigns', apSeconds:n=>`after ${n} s`,
    apMaxKm:'Maximum distance', apKm:n=>`${n} km`,
    apRulesTitle:'Selection rules (in this order)',
    apRules:['Exactly the category asked for. Never a higher, dearer one by itself.','Every piece of equipment asked for.',
      'The driver is on duty and sent a location in the last 2 minutes.','The nearest by road (km). Without routing, straight-line distance, and the log says so.',
      'If the driver does not take it or time runs out, the next on the list.'],
    apHumanTitle:'A person always decides',
    apHuman:['Only a higher category is free (dearer, needs the patient\'s consent)','No suitable ambulance is free, or all are beyond the maximum distance','The patient wants to cancel','Two drivers in a row did not take it'],
    apFree:'Cost ৳0: the autopilot runs on this server by fixed rules. No patient data goes to any AI service. No minutes are shown anywhere, only km.',
    apSaved:'Autopilot settings saved.',
    apWillAct:s=>`If you don't take it, the autopilot assigns the best ambulance in ${s} s`, apActingNow:'The autopilot is choosing…',
    apTakeOver:'I\'ll take it',
    apHeld:{operator:'You took this over: the autopilot will not act on it.',
      upgrade:'Your decision is needed: only a higher category is free. Call the patient to confirm the fare.',
      none:'Your decision is needed: no suitable ambulance with a fresh location is free.',
      too_far:'Your decision is needed: suitable ambulances are beyond the maximum distance.',
      rejections:'Your decision is needed: two drivers in a row did not take it.'},
    apLogTitle:'Autopilot log',
    apLogAssigned:(v,km,road)=>`assigned ${v} · ${km} km ${road ? 'by road' : 'straight line (no road routing)'}`,
    apLogOthers:'Other options', apLogHuman:'sent to you',
    apToday:(a,h)=>`Today: ${a} assigned by itself · ${h} sent to you`, secondsLeft:s=>`${s} s to respond`, windowEnded:'Response window ended',
    confirm:'Confirm', cancel:'Cancel', close:'Close', ok:'OK',
    resetMap:'Reset map', openPickup:'Open pickup directions', openHospital:'Open hospital directions',
    relativeMap:'Relative GPS map · drag or scroll to explore. No road ETA.', pickup:'Pickup', hospital:'Hospital',
    zoomIn:'Zoom in', zoomOut:'Zoom out', streetMapLabel:'Street map. Use arrow keys to pan.',
    locTitle:'Location sharing', locStart:'Share vehicle location', locStop:'Stop sharing',
    locHelp:'Keep this page visible and the phone unlocked. Backgrounded browsers may pause location sharing.',
    locOff:'Location sharing is off.', locWaiting:'Waiting for the first GPS fix.', locShared:t=>'Location shared at '+t+'.',
    locDenied:'Location permission denied. Enable it in the browser to share your location.', locNoFix:'Could not get a fresh GPS fix.',
    locHttps:"Open the portal over HTTPS on the driver's phone.", offerExpired:'The linked driver offer has expired or is unavailable.',
    noJobs:'No active assignments.', accept:'Accept assignment', rejectReason:'Rejection reason',
    reject:'Reject and return to operator', enterReason:'Enter a reason.', enRoute:'On the way',
    arrivedBtn:'At patient location', onboardBtn:'Patient on board', completeBtn:'Complete trip',
    cancelPending:'Contact the operator to confirm cancellation before taking any other assignment.',
    addAmbulance:'Add ambulance', editAmbulance:'Edit ambulance', registration:'Registration number',
    driver:'Driver', notes:'Notes (optional)', save:'Save', chooseDriver:'Choose a driver', noFreeDriver:'No active driver without a vehicle. Add a driver first.',
    vehicleHelp:'New ambulances start offline. Once marked available, the driver must keep sharing location; after 10 minutes without a signal the ambulance goes offline automatically.', edit:'Edit', status:'Status',
    gps:'GPS', noFix:'No recent fix', availability:'Availability', update:'Update', noVehicles:'No ambulances enrolled.',
    addDriver:'Add driver', driverName:"Driver's name", mobile:'Mobile number', vehicle:'Vehicle', actions:'Actions',
    active:'Active', inactive:'Inactive', pwPending:'Password change pending', resetPw:'Reset password', deactivate:'Deactivate',
    activate:'Activate', noDrivers:'No drivers yet.', driverCreated:'Driver login created',
    oneTimeShown:'This one-time password is shown only once. Give it to the driver securely now; they choose a new one at first sign-in.',
    loginLabel:'Login (mobile)', resetConfirm:'Create a new one-time password? The driver will be signed out.',
    deactivateConfirm:'Deactivate this driver? Their ambulance goes offline and they are signed out.', activateConfirm:'Reactivate this driver?',
    orgProfile:'Organization profile', orgId:'Organization ID', drivers:'Drivers', vehicles:'Ambulances', saved:'Saved.',
    profileHelp:'This address and location are used to match nearby patients. Changes are recorded in the audit log.',
    passwordSaved:'Password saved.', locationFailed:'Could not get a location. Enter it by hand.', sandboxDriver:'Sandbox driver login',
    notFoundView:'Nothing found.', loading:'Loading…',
    roadKm:k=>`${k} km by road`, gpsAge:s=>`GPS ${s} s ago`,
    upgradesTitle:'Higher category (ICU) · fare may be higher', reserveUpgrade:id=>'Reserve upgrade '+id,
    upgradeConfirm:'The patient asked for a Basic ambulance. An ICU ambulance may cost more. Have you confirmed the fare with the patient by phone?',
    onlyUpgrades:'No ambulance of the requested category is available. Offer a higher category only with the patient\'s consent.', higherCategory:'Higher category',
    signalAgo:m=>m<1?'Signal just now':`Last signal ${m} min ago`, autoOffline:'No signal · automatically offline',
    soundOn:'Alert sound on (press to mute)', soundOff:'Alert sound muted (press to turn on)',
    notifyEnable:'Turn on desktop notifications', notifyOn:'Desktop notifications on', notifyBlocked:'Notifications are blocked in this browser. Allow them in the browser settings.',
    notifyTitle:'Med.ai: new emergency request', notifyBody:'Open the portal to see the request.', titleAlert:n=>`(${n}) New emergency request`,
    alertBanner:n=>`${n} new emergency request(s)! Click once in the request list to stop the alert.`,
    alertMuted:'Alert sound is muted.', alertHelp:'New requests play a sound, flash the tab title and (if enabled) show a desktop notification. Notifications contain no patient details.',
    pushTitle:'Offer alerts on this phone', pushEnable:'Turn on alerts', pushOn:'Alerts on for this phone', pushOff:'Turn off alerts',
    pushHelp:'When on, a new offer shows a notification even with the browser closed or the phone locked. It contains no patient details. Keep internet and notifications on.',
    pushTest:'Send a test alert', pushTestSent:(n,d)=>`Sent to ${n} of ${d} device(s). A notification should appear within seconds.`,
    pushDenied:'Notifications are blocked in this browser. Allow them in the site settings.',
    pushUnsupported:'Push alerts do not work in this browser (needs HTTPS and Chrome or Samsung Internet on Android). The operator will phone you.',
    pushNoPermission:'Notification permission was not given.', pushLabel:'Driver alert',
    pushSt:{queued:'Sending…',sending:'Sending…',sent:'Push sent to the driver\'s phone (delivery not confirmed)',
      no_device:'Driver has no alerts turned on · phone the driver',failed:'Push could not be sent · phone the driver',closed:'Closed'},
    offerBanner:'New ambulance offer! Accept or reject below.', offerTitle:'New ambulance offer',
    vFleetMap:'Live map', fleetList:'Vehicles and trips', liveNow:s=>`Live · ${s} s ago`, noLivePosition:'No live position',
    noVehicleYet:'No vehicle yet', fleetMapEmpty:'No live positions right now.', fleetListEmpty:'No active trips or ambulances on duty.',
    noTiles:'Map tiles are not configured.', fleetMapHelp:'Only recent positions are drawn. An old position is never shown as live.',
    eq:{oxygen:'Oxygen',stretcher:'Stretcher',monitor:'Cardiac monitor',ventilator:'Ventilator',neonatal:'Neonatal kit'},
    cat:{basic:'Basic',advanced:'Advanced (ICU)',neonatal:'Neonatal'},
    em:{accident:'Accident',unconscious:'Unconscious',breathing:'Breathing difficulty',chest_pain:'Chest pain',injury:'Injury',other:'Other'},
    st:{autopilot_assigned:'Autopilot assigned',autopilot_needs_human:'Autopilot sent it to the operator',autopilot_operator_took_over:'Operator took it over',queued:'Waiting for operator',awaiting_driver:'Reserved · waiting for driver',dispatched:'Driver accepted',en_route:'On the way',
      arrived:'At patient location',onboard:'Patient on board',completed:'Completed',cancelled:'Cancelled',cancel_requested:'Cancellation pending',
      declined:'Declined',no_coverage:'No confirmed ambulance',expired:'Expired',available:'Available',offline:'Offline',
      out_of_service:'Out of service',busy:'Busy',on_the_way:'On the way',at_patient_location:'At patient location',
      manual:'Call driver manually',submitted_to_gateway:'Submitted to SMS gateway (not delivery confirmation)'},
  },
};
let lang = localStorage.getItem('medai-portal-lang') === 'en' ? 'en' : 'bn';
function t(key, ...args) {
  const v = TEXT[lang][key] ?? TEXT.en[key] ?? key;
  return typeof v === 'function' ? v(...args) : v;
}
const label = s => TEXT[lang].st[s] || String(s).replaceAll('_', ' ');
const eqName = e => TEXT[lang].eq[e] || e;
const catName = c => TEXT[lang].cat[c] || c;
function applyLanguage() {
  document.documentElement.lang = lang;
  document.querySelectorAll('[data-t]').forEach(n => { n.textContent = t(n.dataset.t); });
  document.querySelectorAll('[data-tp]').forEach(n => { n.placeholder = t(n.dataset.tp); });
  document.querySelectorAll('[data-lang-toggle]').forEach(b => {
    b.textContent = t('langOther');
    b.lang = lang === 'bn' ? 'en' : 'bn';
  });
  if (sandbox) get('signup-help').textContent = t('signupSandbox');
}

/* ---------- Theme ---------- */
const darkQuery = matchMedia('(prefers-color-scheme: dark)');
let themeChoice = localStorage.getItem('medai-portal-theme') || 'dark';
function applyTheme() {
  const resolved = themeChoice === 'system' ? (darkQuery.matches ? 'dark' : 'light') : themeChoice;
  document.documentElement.dataset.theme = resolved;
  document.querySelectorAll('[data-theme-set]').forEach(b =>
    b.setAttribute('aria-pressed', String(b.dataset.themeSet === themeChoice)));
}
darkQuery.addEventListener('change', applyTheme);
document.querySelectorAll('[data-theme-set]').forEach(b => b.onclick = () => {
  themeChoice = b.dataset.themeSet;
  localStorage.setItem('medai-portal-theme', themeChoice);
  applyTheme();
});

/* ---------- Small DOM helpers ---------- */
let token = '', permissions = [], last = '', running = false, generation = 0, gpsWatch = null;
let sandbox = false, tileConfig = null, clockOffset = 0, accountName = '';
let view = '', selectedRequest = null, lastBoard = null, boardBase = null, latestJobs = [];

function el(tag, text = '', cls = '') {
  const n = document.createElement(tag);
  if (text !== '') n.textContent = text;
  if (cls) n.className = cls;
  return n;
}
function notice(text, error = false) {
  const node = get('app').hidden ? get('notice') : get('app-notice');
  if (node.textContent === text && node.classList.contains('error') === error) return;
  node.textContent = text;
  node.classList.toggle('error', error);
}
function clearNotice() { get('notice').textContent = ''; get('app-notice').textContent = ''; }
function action(text, fn, cls = 'primary-btn', reload = true) {
  const b = el('button', text, cls);
  b.type = 'button';
  b.onclick = async () => {
    if (b.disabled) return;
    b.disabled = true;
    try { await fn(); if (reload) { last = ''; await refresh(); } }
    catch (e) { notice(e.message, true); }
    finally { b.disabled = false; }
  };
  return b;
}
function chip(text, cls = '') { return el('span', text, 'chip' + (cls ? ' ' + cls : '')); }
const statusTone = s => ({queued:'danger', awaiting_driver:'warn', cancel_requested:'warn', out_of_service:'danger',
  no_coverage:'danger', dispatched:'green', en_route:'green', arrived:'green', onboard:'green', available:'green', busy:'info'})[s] || '';
const statusChip = s => chip(label(s), statusTone(s));
function facts(pairs) {
  const dl = el('dl', '', 'facts');
  for (const [k, v] of pairs) {
    if (v === undefined) continue;
    const dd = el('dd');
    if (v instanceof Node) dd.append(v); else dd.textContent = v ?? t('notRecorded');
    dl.append(el('dt', k), dd);
  }
  return dl;
}
function link(title, url) { const a = el('a', title); a.href = url; a.target = '_blank'; a.rel = 'noopener noreferrer'; return a; }
function phoneLink(phone) {
  const a = el('a', String(phone || ''));
  if (/^[+0-9 -]{5,35}$/.test(phone || '')) a.href = 'tel:' + phone.replace(/[^+0-9]/g, '');
  return a;
}
function mapLink(p, title = t('openPickup')) {
  return link(title, 'https://www.google.com/maps/dir/?api=1&destination=' + encodeURIComponent(p.lat + ',' + p.lng));
}
function panel(title, icon = '') {
  const p = el('section', '', 'panel');
  if (title) {
    const head = el('div', '', 'panel-head'), tl = el('div', '', 'title');
    if (icon) tl.append(el('span', icon, 'panel-icon'));
    tl.append(el('h3', title));
    head.append(tl);
    p.append(head);
  }
  return p;
}
function field(text, input) { const l = el('label'); l.append(el('span', text), input); return l; }
function input(name, attrs = {}) {
  const i = el(attrs.tag || 'input');
  i.name = name;
  for (const [k, v] of Object.entries(attrs)) if (k !== 'tag') i[k] = v;
  return i;
}
const coords = p => Number(p.lat).toFixed(5) + ', ' + Number(p.lng).toFixed(5);
const fmtTime = d => d.toLocaleTimeString(lang === 'bn' ? 'bn-BD' : 'en-GB');
const fmtDate = d => d.toLocaleString(lang === 'bn' ? 'bn-BD' : 'en-GB');

/* ---------- Dialog (replaces window.confirm, translated) ---------- */
function dialog(title, content, buttons) {
  const d = get('dialog');
  get('dialog-title').textContent = title;
  get('dialog-content').replaceChildren(...content);
  get('dialog-actions').replaceChildren(...buttons.map(([text, value, cls]) => {
    const b = el('button', text, cls); b.value = value; return b;
  }));
  d.returnValue = '';
  return new Promise(resolve => {
    d.addEventListener('close', () => resolve(d.returnValue), {once: true});
    d.showModal();
  });
}
async function ask(text, danger = false) {
  const answer = await dialog(t('confirm'), [el('p', text)],
    [[t('cancel'), 'no', 'soft-btn'], [t('confirm'), 'yes', danger ? 'danger-btn' : 'primary-btn']]);
  return answer === 'yes';
}
function showSecret(title, login, secret) {
  return dialog(title, [el('p', t('oneTimeShown'), 'muted'), facts([[t('loginLabel'), login]]), el('p', secret, 'secret')],
    [[t('ok'), 'ok', 'primary-btn']]);
}

/* ---------- API ---------- */
// On Cloudflare Pages the portal is a static site and the API is on another
// host (Render); the build writes that address into <meta name="medai-api">.
// Served by the backend itself the meta tag is absent and calls stay same-origin.
const API_BASE = (document.querySelector('meta[name="medai-api"]')?.content || '').replace(/\/+$/, '');
async function api(path, method = 'GET', body) {
  const response = await fetch(API_BASE + '/api' + path, {method,
    headers: {'Content-Type': 'application/json', ...(token ? {Authorization: 'Bearer ' + token} : {})},
    body: body === undefined ? undefined : JSON.stringify(body), cache: 'no-store', signal: AbortSignal.timeout(7000)});
  if (response.status === 204) return null;
  const data = await response.json().catch(() => null);
  if (!response.ok) {
    const error = new Error(typeof data?.detail === 'string' ? data.detail
      : Array.isArray(data?.detail) ? data.detail.map(d => String(d.loc?.at(-1) || 'field') + ': ' + d.msg).join('; ')
      : 'Request not confirmed (' + response.status + ').');
    error.status = response.status;
    throw error;
  }
  return data;
}
const current = () => permissions[Number(get('role').value)];
// The sign-in is remembered on this device until sign-out or the 7-day session ends.
// An operator's password reset or deactivation ends it on the server immediately.
const SESSION_KEY = 'medai-portal-session';
const remember = value => { try { value ? localStorage.setItem(SESSION_KEY, value) : localStorage.removeItem(SESSION_KEY); } catch (_) {} };
const partnerBase = () => '/sos/partner/' + encodeURIComponent(current().org_id);

/* ---------- Sign in, sign up, first password ---------- */
function showGate(form) {
  get('app').hidden = true;
  get('gate').hidden = false;
  for (const id of ['login', 'signup', 'password-form']) get(id).hidden = id !== form;
}
function stopGPS() { if (gpsTimer !== null) clearInterval(gpsTimer); gpsTimer = null; gpsWatch = null; gpsMessage = t('locOff'); }
function reset() {
  generation++; stopGPS(); token = ''; permissions = []; remember(''); last = ''; lastBoard = null; boardBase = null;
  selectedRequest = null; latestJobs = []; view = ''; accountName = '';
  get('dispatch-search').value = ''; get('active').replaceChildren();
  get('signup').reset(); get('password-form').reset();
  showGate('login');
  clearAlerts();
  clearNotice();
  notice(t('signedOut'));
}
function loginId(value) {
  const raw = value.trim();
  if (raw.includes('@')) return raw;
  let phone = raw.replace(/[\s()-]/g, '');
  if (phone.startsWith('+88')) phone = phone.slice(3); else if (phone.startsWith('88')) phone = phone.slice(2);
  return /^01[0-9]{9}$/.test(phone) ? phone + '@driver.medai.local' : raw;
}
get('login').onsubmit = async e => {
  e.preventDefault();
  const form = e.currentTarget, f = new FormData(form), button = form.querySelector('button');
  button.disabled = true;
  try {
    const session = await api('/auth/login', 'POST', {email: loginId(f.get('email')), password: f.get('password')});
    token = session.token;
    remember(token);
    await afterSignIn();
  } catch (err) { reset(); notice(err.message, true); }
  finally { form.reset(); button.disabled = false; }
};
async function afterSignIn() {
  const account = await api('/sos/account');
  accountName = account.name || '';
  if (account.must_change_password) { clearNotice(); showGate('password-form'); get('password-form').elements.current.focus(); return; }
  await showRole();
}
get('password-form').onsubmit = async e => {
  e.preventDefault();
  const form = e.currentTarget, f = new FormData(form), button = form.querySelector('button');
  button.disabled = true;
  try {
    await api('/sos/account/password', 'POST', {current: f.get('current'), new: f.get('new')});
    form.reset();
    await showRole();
    notice(t('passwordSaved'));
  } catch (err) {
    if (err.status === 401) { reset(); notice(t('sessionExpired'), true); } else notice(err.message, true);
  } finally { button.disabled = false; }
};
get('logout').onclick = async () => {
  // A signed-out phone should not receive offers.
  if (current()?.role === 'driver') await removePush(driverBase()).catch(() => {});
  try { await api('/auth/logout', 'POST'); } catch (_) {}
  reset();
};
get('refresh').onclick = () => { closeMenu(); last = ''; if (isManagement()) render(); refresh(); };

async function showRole() {
  permissions = await api('/sos/roles');
  if (!permissions.length) {
    const history = await api('/sos/partner/enrollment');
    if (history.length) {
      const item = history[0];
      await api('/auth/logout', 'POST'); reset();
      notice(t('pending', item.organization_id));
    } else {
      showSignup(true);
      notice(t('registerPrompt'));
    }
    return;
  }
  get('role').replaceChildren(...permissions.map((p, i) => {
    const o = el('option', (p.org_name || p.org_id) + ' · ' + (p.role === 'operator' ? t('roleOperator') : t('roleDriver')));
    o.value = String(i); return o;
  }));
  get('role').hidden = permissions.length < 2;
  get('gate').hidden = true;
  get('app').hidden = false;
  clearNotice();
  if (sandbox) notice(t('sandboxNotice'));
  const initials = (accountName || current().org_name || '?').trim().split(/\s+/).slice(0, 2).map(w => w[0]).join('').toUpperCase();
  get('avatar').textContent = initials || '?';
  get('avatar').setAttribute('aria-label', accountName || 'Account');
  get('avatar-name').textContent = accountName;
  roleChanged();
}
function showSignup(existing = false) {
  showGate('signup');
  const form = get('signup');
  for (const l of form.querySelectorAll('.new-account')) {
    l.hidden = existing;
    l.querySelector('input').disabled = existing;
  }
  if (sandbox) {
    form.elements.phone.value = '01700000000';
    form.elements.lat.value = '23.7806';
    form.elements.lng.value = '90.4070';
  }
}
get('open-signup').onclick = () => showSignup();
get('back-login').onclick = async () => { try { if (token) await api('/auth/logout', 'POST'); } catch (_) {} reset(); };
function fillLocation(form) {
  if (!navigator.geolocation) { notice(t('locationFailed'), true); return; }
  navigator.geolocation.getCurrentPosition(p => {
    form.elements.lat.value = p.coords.latitude.toFixed(6);
    form.elements.lng.value = p.coords.longitude.toFixed(6);
  }, () => notice(t('locationFailed'), true), {enableHighAccuracy: true, timeout: 10000, maximumAge: 0});
}
get('signup').querySelector('[data-use-location]').onclick = () => fillLocation(get('signup'));
get('signup').onsubmit = async e => {
  e.preventDefault();
  const form = e.currentTarget, f = new FormData(form), button = form.querySelector('[type=submit]');
  button.disabled = true;
  try {
    if (!token) {
      const session = await api('/auth/register', 'POST', {email: f.get('email'), password: f.get('password'), name: f.get('name')});
      token = session.token;
      remember(token);
    }
    accountName = f.get('name') || accountName;
    const result = await api('/sos/partner/enrollment', 'POST', {
      ...Object.fromEntries(['name', 'organization', 'address', 'phone'].map(k => [k, f.get(k)])),
      lat: Number(f.get('lat')), lng: Number(f.get('lng'))});
    form.reset();
    if (result.driver_email) await showSecret(t('sandboxDriver'), result.driver_email, result.driver_password);
    await showRole();
  } catch (err) { notice(err.message + t('emailExists'), true); }
  finally { button.disabled = false; }
};

/* ---------- Shell: navigation, search, bell, menus ---------- */
const NAV = {
  operator: [['gOverview', [['dashboard', '▦', 'vDashboard']]],
    ['gDispatch', [['requests', '✚', 'vRequests'], ['fleetmap', '⌖', 'vFleetMap'], ['history', '↺', 'vHistory']]],
    ['gManagement', [['ambulances', '🚑', 'vAmbulances'], ['drivers', '👤', 'vDrivers'], ['organization', '🏥', 'vOrganization']]]],
  driver: [['gDriver', [['trips', '✚', 'vTrips'], ['location', '⌖', 'vLocation']]]],
};
const isManagement = () => ['ambulances', 'drivers', 'organization'].includes(view);
const isBoardView = () => ['dashboard', 'requests', 'history', 'fleetmap'].includes(view);
function buildNav() {
  const p = current(), nav = get('nav');
  nav.replaceChildren();
  if (!p) return;
  for (const [group, items] of NAV[p.role] || []) {
    nav.append(el('p', t(group), 'nav-group'));
    for (const [id, icon, key] of items) {
      const b = el('button', '', 'nav-item');
      b.type = 'button'; b.dataset.view = id;
      b.append(el('span', icon, 'ico'), el('span', t(key)));
      if (id === 'requests') { const c = el('span', '', 'count'); c.id = 'nav-count'; c.hidden = true; b.append(c); }
      if (id === view) b.setAttribute('aria-current', 'page');
      nav.append(b);
    }
  }
}
get('nav').onclick = e => {
  const id = e.target.closest('button')?.dataset.view;
  if (id) { go(id); get('sidebar').classList.remove('open'); get('menu-btn').setAttribute('aria-expanded', 'false'); }
};
function go(id) {
  view = id;
  get('nav').querySelectorAll('.nav-item').forEach(b =>
    b.dataset.view === id ? b.setAttribute('aria-current', 'page') : b.removeAttribute('aria-current'));
  get('search-field').hidden = !['requests', 'history', 'ambulances', 'drivers'].includes(id);
  // Messages belong to the page they came from; live warnings are re-raised by the next refresh.
  get('app-notice').textContent = '';
  if (sandbox) notice(t('sandboxNotice'));
  if (lastBoard && !lastBoard.enabled) notice(t('intakeOff') + '. ' + t('intakeOffHelp'), true);
  render();
  if (id === 'requests') acknowledge();  // opening the request list is the operator's response
  get('main').focus({preventScroll: true});
}
function roleChanged() {
  generation++; last = ''; lastBoard = null; boardBase = null; selectedRequest = null; latestJobs = []; stopGPS(); fleetMapState = null;
  get('active').replaceChildren();
  const p = current();
  get('bell').hidden = p.role !== 'operator';
  clearAlerts();
  view = p.role === 'operator' ? 'dashboard' : 'trips';
  buildNav();
  go(view);
  refresh();
}
get('role').onchange = roleChanged;
get('dispatch-search').oninput = () => { if (isBoardView()) redrawBoard(); else if (isManagement()) filterManagement(); };
document.addEventListener('keydown', e => {
  if ((e.ctrlKey || e.metaKey) && e.key.toLowerCase() === 'k' && !get('app').hidden && !get('search-field').hidden) {
    e.preventDefault(); get('dispatch-search').focus();
  }
  if (e.key === 'Escape') closeMenu();
});
get('bell').onclick = () => go('requests');
get('menu-btn').onclick = () => {
  const open = get('sidebar').classList.toggle('open');
  get('menu-btn').setAttribute('aria-expanded', String(open));
};
function closeMenu() { get('avatar-menu').hidden = true; get('avatar').setAttribute('aria-expanded', 'false'); }
get('avatar').onclick = e => {
  e.stopPropagation();
  const open = get('avatar-menu').hidden;
  get('avatar-menu').hidden = !open;
  get('avatar').setAttribute('aria-expanded', String(open));
};
document.addEventListener('click', e => { if (!e.target.closest('.avatar-wrap')) closeMenu(); });
document.querySelectorAll('[data-lang-toggle]').forEach(b => b.onclick = () => {
  lang = lang === 'bn' ? 'en' : 'bn';
  localStorage.setItem('medai-portal-lang', lang);
  applyLanguage();
  if (!get('app').hidden && current()) {
    get('role').querySelectorAll('option').forEach((o, i) => {
      const p = permissions[i];
      o.textContent = (p.org_name || p.org_id) + ' · ' + (p.role === 'operator' ? t('roleOperator') : t('roleDriver'));
    });
    if (gpsWatch === null) gpsMessage = t('locOff');
    buildNav(); last = ''; render(); refresh();
  }
});
function setBell(count) {
  get('bell-count').textContent = String(count);
  get('bell-count').hidden = !count;
  const nc = get('nav-count');
  if (nc) { nc.textContent = String(count); nc.hidden = !count; }
}

/* ---------- Rendering ---------- */
function pageTitle(key) { return el('h1', t(key), 'page'); }
function render() {
  const block = get('active');
  if (!current()) return;
  if (isBoardView()) { redrawBoard(); return; }
  block.replaceChildren();
  if (view === 'ambulances') ambulancesView(block);
  else if (view === 'drivers') driversView(block);
  else if (view === 'organization') organizationView(block);
  else if (view === 'trips' || view === 'location') driverPanels(block, boardBase, latestJobs);
}
function redrawBoard() {
  const block = get('active');
  if (!lastBoard) { block.replaceChildren(el('p', t('loading'), 'muted')); return; }
  block.replaceChildren();
  operatorPanels(block, boardBase, lastBoard);
  updateDeadlines();
}
function greeting() {
  const h = new Date().getHours();
  return t(h < 5 ? 'night' : h < 12 ? 'morning' : h < 17 ? 'afternoon' : h < 21 ? 'evening' : 'night');
}
function hero(board) {
  const p = current(), card = el('section', '', 'hero');
  const name = accountName || p.org_name || '';
  const av = el('div', (name.trim()[0] || '✚').toUpperCase(), 'hero-avatar');
  const text = el('div', '', 'hero-text');
  text.append(el('h2', greeting() + (name ? ', ' + name + '!' : '!')),
    el('p', new Date().toLocaleDateString(lang === 'bn' ? 'bn-BD' : 'en-GB', {weekday: 'long', year: 'numeric', month: 'long', day: 'numeric'}), 'muted'));
  const chips = el('div', '', 'chips');
  chips.append(chip(p.org_name || p.org_id), chip(p.role === 'operator' ? t('roleOperator') : t('roleDriver')));
  if (sandbox) chips.append(chip(t('sandbox'), 'warn'));
  chips.append(chip('✓ ' + t('verified'), 'green'));
  if (board?.autopilot && board.autopilot.mode !== 'off') chips.append(chip(t('apTitle') + ': ' + TEXT[lang].apMode[board.autopilot.mode], 'info'));
  text.append(chips);
  card.append(av, text);
  return card;
}

function operatorPanels(container, base, board) {
  if (view === 'fleetmap') { fleetMapView(container, board); return; }
  const activeList = board.requests.filter(r => activeStates.includes(r.status));
  const history = board.requests.filter(r => !activeStates.includes(r.status));
  const q = get('dispatch-search').value.trim().toLowerCase();
  const matches = (...values) => !q || values.filter(Boolean).join(' ').toLowerCase().includes(q);
  if (view === 'dashboard') {
    container.append(hero(board));
    const cards = el('div', '', 'grid');
    const intake = panel(board.enabled ? t('intakeOn') : t('intakeOff'), '◉');
    intake.querySelector('.panel-head').append(chip(board.enabled ? t('intakeOn') : t('intakeOff'), board.enabled ? 'info' : 'danger'));
    intake.append(el('p', board.enabled ? t('intakeOnHelp') : t('intakeOffHelp'), 'muted'));
    const open = el('button', t('viewRequests'), 'ghost-btn'); open.type = 'button'; open.onclick = () => go('requests');
    intake.append(open, el('p', t('alertHelp'), 'muted small'));
    if ('Notification' in window) {
      if (Notification.permission === 'granted') intake.append(chip('✓ ' + t('notifyOn'), 'green'));
      else if (Notification.permission === 'denied') intake.append(el('p', t('notifyBlocked'), 'banner error'));
      else {
        const allow = el('button', t('notifyEnable'), 'soft-btn'); allow.type = 'button';
        allow.onclick = async () => { await Notification.requestPermission(); redrawBoard(); };
        intake.append(allow);
      }
    }
    const total = board.fleet.length, avail = board.fleet.filter(v => v.status === 'available').length;
    const ready = panel(t('fleetReady'), '🚑');
    ready.querySelector('.panel-head').append(chip(total ? Math.round(avail * 100 / total) + '%' : '0%', avail ? 'green' : ''));
    const bar = el('div', '', 'progress'), fill = el('i');
    fill.style.width = (total ? avail * 100 / total : 0) + '%';
    bar.append(fill);
    ready.append(el('p', t('fleetReadyHelp', avail, total), 'muted'), bar);
    const ap = board.autopilot || {mode: 'off'};
    const pilot = panel(t('apTitle'), '⚙');
    pilot.querySelector('.panel-head').append(chip(TEXT[lang].apMode[ap.mode], ap.mode === 'off' ? '' : 'green'));
    pilot.append(el('p', TEXT[lang].apModeHelp[ap.mode], 'muted'));
    if (ap.mode !== 'off') pilot.append(el('p', t('apToday', ap.assigned_today, ap.to_people_today), 'small'));
    const setup = el('button', t('apOpenSettings'), 'ghost-btn'); setup.type = 'button'; setup.onclick = () => go('organization');
    pilot.append(setup);
    cards.append(intake, ready, pilot);
    container.append(cards);
    const metrics = el('div', '', 'metrics');
    metrics.classList.add('section-gap');
    for (const [title, count, alert] of [
      [t('mAwaitOp'), activeList.filter(r => r.status === 'queued').length, true],
      [t('mAwaitDriver'), activeList.filter(r => r.status === 'awaiting_driver').length, false],
      [t('mActive'), activeList.filter(r => trackingStates.includes(r.status)).length, false],
      [t('mAvailable'), avail, false],
    ]) {
      const m = el('div', '', 'metric' + (alert && count ? ' alert' : ''));
      m.append(el('span', title), el('strong', String(count)));
      metrics.append(m);
    }
    container.append(metrics);
  } else container.append(pageTitle(view === 'history' ? 'vHistory' : 'vRequests'));

  let list = container;
  if (view !== 'history') {
    const grid = el('div', '', 'board'), queue = el('div'), mapCard = panel(t('opsMap'), '⌖');
    mapCard.classList.add('sticky-map');
    grid.append(queue, mapCard);
    container.append(grid);
    const focused = activeList.find(r => r.id === selectedRequest) || activeList[0];
    if (focused?.patient) {
      const vehicles = focused.assignment ? [{id: focused.assignment.ambulance_id, location: focused.assignment.location}] : focused.recommended || [];
      streetMap(mapCard, focused, vehicles);
    } else mapCard.append(el('p', t('mapEmpty'), 'muted'));
    list = queue;
  }
  const head = el('div', '', 'section-title');
  head.append(el('h2', view === 'history' ? t('historyTitle') : t('queueTitle', activeList.length)));
  list.append(head);
  const shown = (view === 'history' ? history : activeList).filter(r =>
    matches(r.id, r.status, label(r.status), r.patient?.address, r.destination?.name, r.assignment?.ambulance_id));
  if (!shown.length) list.append(el('p', q ? t('noMatch') : view === 'history' ? t('noHistory') : t('noActive'), 'muted'));
  for (const r of shown) list.append(requestCard(r, base, board));
}

function requestCard(r, base, board) {
  const card = panel('', '');
  card.classList.add('request', r.status);
  const head = el('div', '', 'panel-head'), tl = el('div', '', 'title');
  tl.append(el('h3', t('request') + ' ' + r.id), statusChip(r.status));
  head.append(tl);
  if (r.status === 'queued' || r.status === 'awaiting_driver') {
    const deadline = chip('', 'warn');
    deadline.dataset.responseDeadline = r.deadline;
    head.append(deadline);
  }
  card.append(head);
  if (r.patient) {
    card.append(facts([
      [t('patientContact'), phoneLink(r.patient.phone)],
      [t('emergency'), TEXT[lang].em[r.patient.emergency] || t('notSupplied')],
      [t('address'), r.patient.address || t('useCoords')],
      [t('location'), coords(r.patient)],
      [t('note'), r.patient.note || t('notSupplied')],
      [t('equipment'), r.patient.equipment.map(eqName).join(', ') || t('notSpecified')],
      [t('category'), r.patient.category ? catName(r.patient.category) : t('notSpecified')],
      [t('destination'), r.destination ? r.destination.name : undefined],
      [t('driverRejection'), r.patient.last_driver_reason || undefined],
    ]));
    if (activeStates.includes(r.status)) {
      const show = el('button', t('showOnMap'), 'soft-btn'); show.type = 'button';
      show.onclick = () => { selectedRequest = r.id; redrawBoard(); };
      card.append(show);
    }
  }
  if (r.history?.some(h => h.action === 'driver_timeout') && r.status === 'queued') card.append(chip(t('driverTimeout'), 'warn'));
  const ap = r.autopilot;
  if (ap && r.status === 'queued') {
    if (ap.held) card.append(el('p', TEXT[lang].apHeld[ap.held] || ap.held, 'banner ' + (ap.held === 'operator' ? '' : 'error')));
    else if (ap.acts_at) {
      const banner = el('div', '', 'banner ap-banner'), text = el('strong');
      text.dataset.autopilotAt = ap.acts_at;
      banner.append(text, action(t('apTakeOver'), () => api(base + '/requests/' + r.id + '/manual', 'POST', {}), 'ghost-btn'));
      card.append(banner);
    }
  }
  const apLog = autopilotLog(r);
  if (apLog) card.append(apLog);
  if (r.assignment) {
    const number = r.assignment.driver?.phone;
    card.append(facts([
      [t('ambulance'), r.assignment.ambulance_id],
      [t('sms'), r.assignment.sms ? label(r.assignment.sms.state) : undefined],
      [t('pushLabel'), r.status === 'awaiting_driver' && r.assignment.push ? TEXT[lang].pushSt[r.assignment.push] || r.assignment.push : undefined],
      [t('phoneFallback'), number ? phoneLink(number) : undefined],
    ]));
  }
  const acts = el('div', '', 'actions');
  if (r.status === 'awaiting_driver' && board.enabled)
    acts.append(action(t('withdraw'), async () => {
      if (await ask(t('withdrawConfirm'))) await api(base + '/requests/' + r.id + '/reassign', 'POST', {});
    }, 'ghost-btn'));
  if (board.enabled && r.status === 'queued') {
    const choices = r.recommended || [];
    if (choices.length) {
      acts.append(action(t('approveBest'), () => api(base + '/requests/' + r.id + '/assign', 'POST', {})));
      acts.append(el('h4', t('suggested')));
    }
    for (const v of choices) {
      const row = el('div', '', 'suggest');
      row.append(vehicleSummary(v), action(t('reserve', v.id), async () => {
        if (await ask(t('reserveConfirm'))) await api(base + '/requests/' + r.id + '/assign', 'POST', {vehicle_id: v.id});
      }, 'ghost-btn'));
      acts.append(row);
    }
    const ups = r.upgrades || [];
    if (ups.length) acts.append(el('h4', t('upgradesTitle')));
    for (const v of ups) {
      const row = el('div', '', 'suggest upgrade');
      row.append(vehicleSummary(v, true), action(t('reserveUpgrade', v.id), async () => {
        if (await ask(t('upgradeConfirm'), true))
          await api(base + '/requests/' + r.id + '/assign', 'POST', {vehicle_id: v.id, upgrade: true});
      }, 'ghost-btn'));
      acts.append(row);
    }
    const select = el('select'); select.setAttribute('aria-label', t('chooseVehicle'));
    for (const v of board.fleet.filter(v => v.status === 'available' && r.patient.equipment.every(e => v.equipment.includes(e)) &&
        (!r.patient.category || r.patient.category === v.category))) {
      const o = el('option', v.id + ' · ' + catName(v.category)); o.value = v.id; select.append(o);
    }
    if (select.options.length) {
      const row = el('div', '', 'row');
      row.append(select, action(t('reserveSelected'), async () => {
        if (await ask(t('reserveConfirm') + ' (' + select.value + ')')) await api(base + '/requests/' + r.id + '/assign', 'POST', {vehicle_id: select.value});
      }, 'ghost-btn'));
      acts.append(row);
    } else acts.append(el('p', ups.length ? t('onlyUpgrades') : t('noSuitable'), 'banner error'));
    acts.append(action(t('decline'), async () => {
      if (await ask(t('declineConfirm'), true)) await api(base + '/requests/' + r.id + '/decline', 'POST', {});
    }, 'danger-btn'));
  }
  if (r.status === 'cancel_requested') acts.append(action(t('confirmCancel'), async () => {
    if (await ask(t('confirmCancelQ'))) await api(base + '/requests/' + r.id + '/confirm-cancel', 'POST', {});
  }));
  if (acts.childNodes.length) card.append(acts);
  if (r.history?.length) {
    const audit = el('details');
    audit.append(el('summary', t('audit')));
    for (const event of r.history) audit.append(el('p', fmtDate(new Date(event.created * 1000)) + ' · ' + label(event.action), 'muted small'));
    card.append(audit);
  }
  return card;
}

function vehicleSummary(v, upgrade = false) {
  const box = el('div');
  box.append(el('strong', v.id + ' · ' + catName(v.category)));
  const why = el('div', '', 'why');
  if (upgrade) why.append(chip(t('higherCategory'), 'warn'));
  // Road distance when the router knows it; otherwise the straight line, labelled as such. Never minutes.
  why.append(v.road_km != null ? chip(t('roadKm', v.road_km), 'green')
    : chip(v.distance_km == null ? t('noGps') : t('straightKm', v.distance_km)));
  if (v.location_recorded) {
    const age = Math.max(0, Math.round(Date.now() / 1000 + clockOffset - v.location_recorded));
    why.append(chip(t('gpsAge', age) + (typeof v.location?.accuracy === 'number' ? ' · ±' + Math.round(v.location.accuracy) + ' m' : '')));
  }
  box.append(why);
  return box;
}

/* ---------- Maps ---------- */
function plot(node, patient, vehicles) {
  if (!patient) return;
  const ns = 'http://www.w3.org/2000/svg', svg = document.createElementNS(ns, 'svg');
  svg.setAttribute('class', 'plot'); svg.setAttribute('role', 'img'); svg.setAttribute('aria-label', t('relativeMap'));
  let box = [0, 0, 100, 64];
  const draw = () => svg.setAttribute('viewBox', box.join(' '));
  draw();
  function tag(name, attrs, text) {
    const x = document.createElementNS(ns, name); Object.entries(attrs).forEach(([k, v]) => x.setAttribute(k, v));
    if (text) x.textContent = text; svg.append(x);
  }
  for (let x = 0; x <= 100; x += 10) tag('line', {x1: x, y1: 0, x2: x, y2: 64, class: 'gridline'});
  for (let y = 0; y <= 64; y += 8) tag('line', {x1: 0, y1: y, x2: 100, y2: y, class: 'gridline'});
  const points = [{name: t('pickup'), point: patient, cls: 'patient'}, ...vehicles.filter(v => v.location).map(v => ({name: v.id, point: v.location, cls: 'vehicle'}))];
  const scale = Math.max(.003, ...points.map(p => Math.max(Math.abs(patient.lng - p.point.lng), Math.abs(patient.lat - p.point.lat) * 1.5)));
  for (const p of points) {
    const x = 49 + (p.point.lng - patient.lng) * 38 / scale, y = 32 - (p.point.lat - patient.lat) * 38 / scale;
    tag('circle', {cx: x, cy: y, r: 1.7, class: p.cls});
    tag('text', {x: x + 2, y: y - 1, class: 'marker-label'}, p.name);
  }
  svg.addEventListener('wheel', e => {
    e.preventDefault(); const f = e.deltaY < 0 ? .85 : 1.15;
    const w = Math.max(12, Math.min(180, box[2] * f)), h = w * .64;
    box = [box[0] + (box[2] - w) / 2, box[1] + (box[3] - h) / 2, w, h]; draw();
  }, {passive: false});
  let cursor;
  svg.addEventListener('pointerdown', e => { cursor = [e.clientX, e.clientY]; svg.setPointerCapture(e.pointerId); });
  svg.addEventListener('pointerup', () => cursor = null);
  svg.addEventListener('pointermove', e => {
    if (!cursor) return;
    box[0] -= (e.clientX - cursor[0]) * box[2] / svg.clientWidth; box[1] -= (e.clientY - cursor[1]) * box[3] / svg.clientHeight;
    cursor = [e.clientX, e.clientY]; draw();
  });
  const controls = el('div', '', 'row');
  // Reset is a local view action; it must not refresh the dispatch board.
  const resetBtn = el('button', t('resetMap'), 'soft-btn'); resetBtn.type = 'button';
  resetBtn.onclick = () => { box = [0, 0, 100, 64]; draw(); };
  controls.append(resetBtn, mapLink(patient));
  node.append(svg, el('p', t('relativeMap'), 'muted small'), controls);
}
function streetMap(node, request, vehicles) {
  const pickup = request.patient;
  if (!tileConfig?.tiles) { plot(node, pickup, vehicles); return; }
  const pins = [[t('pickup'), pickup, ''], ...vehicles.filter(v => v.location).map(v => [v.id, v.location, 'vehicle'])];
  if (request.destination?.pin) pins.push([t('hospital'), request.destination.pin, 'destination']);
  const map = tileMap(pickup, 14, [mapLink(pickup)]);
  map.setPins(pins);
  node.append(map.root);
}
// A tile map whose markers can be replaced without losing the operator's pan and zoom.
function tileMap(center, startZoom, extraControls = []) {
  const root = el('div');
  const surface = el('div', '', 'street-map');
  surface.tabIndex = 0;
  surface.setAttribute('aria-label', t('streetMapLabel'));
  const credit = el('p', tileConfig.attribution || '', 'map-attribution');
  if (tileConfig.tiles.startsWith('https://tile.openstreetmap.org/')) {
    credit.textContent = '';
    credit.append(link(tileConfig.attribution, 'https://www.openstreetmap.org/copyright'));
  }
  const controls = el('div', '', 'row');
  const zoomIn = el('button', '+', 'soft-btn'), zoomOut = el('button', '−', 'soft-btn');
  zoomIn.type = zoomOut.type = 'button';
  zoomIn.setAttribute('aria-label', t('zoomIn'));
  zoomOut.setAttribute('aria-label', t('zoomOut'));
  controls.append(zoomIn, zoomOut, ...extraControls);
  root.append(surface, credit, controls);
  let zoom = startZoom, offsetX = 0, offsetY = 0, pins = [];
  const project = p => {
    const scale = 256 * 2 ** zoom;
    const sin = Math.sin(Math.max(-85, Math.min(85, p.lat)) * Math.PI / 180);
    return [(p.lng + 180) / 360 * scale, (.5 - Math.log((1 + sin) / (1 - sin)) / (4 * Math.PI)) * scale];
  };
  function paint() {
    if (!surface.isConnected) return;
    const [x, y] = project(center);
    const originX = x - surface.clientWidth / 2 - offsetX, originY = y - surface.clientHeight / 2 - offsetY;
    const seen = new Map(Array.from(surface.querySelectorAll('img'), tile => [tile.dataset.key, tile]));
    const count = 2 ** zoom;
    const place = (element, left, top) => { element.style.left = left + 'px'; element.style.top = top + 'px'; };
    for (let col = Math.floor(originX / 256); col <= Math.floor((originX + surface.clientWidth) / 256); col++) {
      for (let row = Math.max(0, Math.floor(originY / 256)); row <= Math.min(count - 1, Math.floor((originY + surface.clientHeight) / 256)); row++) {
        const key = [zoom, col, row].join('/');
        let tile = seen.get(key);
        if (tile) seen.delete(key);
        else {
          tile = new Image(256, 256);
          tile.alt = '';
          tile.dataset.key = key;
          tile.src = tileConfig.tiles.replace('{z}', zoom).replace('{x}', (col % count + count) % count).replace('{y}', row);
          surface.append(tile);
        }
        place(tile, col * 256 - originX, row * 256 - originY);
      }
    }
    for (const tile of seen.values()) tile.remove();
    surface.querySelectorAll('.map-marker').forEach(marker => marker.remove());
    for (const [name, point, kind] of pins) {
      const [px, py] = project(point);
      const marker = el('span', name, 'map-marker ' + kind);
      place(marker, px - originX, py - originY);
      surface.append(marker);
    }
  }
  const moveZoom = step => {
    const next = Math.max(5, Math.min(18, zoom + step)), scale = 2 ** (next - zoom);
    offsetX *= scale; offsetY *= scale; zoom = next; paint();
  };
  zoomIn.onclick = () => moveZoom(1);
  zoomOut.onclick = () => moveZoom(-1);
  surface.onkeydown = e => {
    const step = {ArrowLeft: [-40, 0], ArrowRight: [40, 0], ArrowUp: [0, -40], ArrowDown: [0, 40]}[e.key];
    if (step) { e.preventDefault(); offsetX += step[0]; offsetY += step[1]; paint(); }
  };
  let pointer = null;
  surface.onpointerdown = e => { pointer = [e.clientX, e.clientY]; surface.setPointerCapture(e.pointerId); };
  surface.onpointerup = surface.onpointercancel = () => { pointer = null; };
  surface.onpointermove = e => {
    if (!pointer) return;
    offsetX += e.clientX - pointer[0]; offsetY += e.clientY - pointer[1]; pointer = [e.clientX, e.clientY]; paint();
  };
  return {root, setPins(next) { pins = next; requestAnimationFrame(paint); }};
}

/* ---------- Operator fleet map ---------- */
// Only positions the server still treats as live are drawn; everything else is listed
// with how long ago it was last heard from, never drawn as if it were current.
let fleetMapState = null;
// Centre and zoom that keep every pin inside the 340 px tall map, even on a narrow phone screen.
function fitView(points) {
  const lats = points.map(p => p.lat), lngs = points.map(p => p.lng);
  const merc = lat => { const sin = Math.sin(lat * Math.PI / 180); return .5 - Math.log((1 + sin) / (1 - sin)) / (4 * Math.PI); };
  const north = Math.max(...lats), south = Math.min(...lats), east = Math.max(...lngs), west = Math.min(...lngs);
  const center = {lat: (north + south) / 2, lng: (east + west) / 2};
  if (points.length < 2) return {center, zoom: 15};
  const width = 280, height = 260; // usable pixels after leaving room for the pin labels
  const spanX = Math.max((east - west) / 360, 1e-6), spanY = Math.max(merc(south) - merc(north), 1e-6);
  const zoom = Math.floor(Math.log2(Math.min(width / (spanX * 256), height / (spanY * 256))));
  return {center, zoom: Math.max(5, Math.min(16, zoom))};
}
function fleetMapView(container, board) {
  container.append(pageTitle('vFleetMap'), el('p', t('fleetMapHelp'), 'muted'));
  const trips = board.requests.filter(r => activeStates.includes(r.status));
  const pins = [], rows = [];
  for (const r of trips) {
    if (r.patient) pins.push([t('pickup') + ' · ' + r.id.slice(0, 6), r.patient, '']);
    const a = r.assignment;
    if (a?.location) pins.push(['🚑 ' + a.ambulance_id, a.location, 'vehicle']);
    rows.push([t('request') + ' ' + r.id.slice(0, 10), label(r.status),
      a ? (a.location ? t('liveNow', age(a.location_recorded)) : t('noLivePosition')) : t('noVehicleYet'), a?.location ? 'green' : 'warn']);
  }
  const onTrip = new Set(trips.map(r => r.assignment?.ambulance_id).filter(Boolean));
  for (const v of board.fleet.filter(v => !onTrip.has(v.id) && v.status !== 'offline' && v.status !== 'out_of_service')) {
    if (v.location) pins.push([v.id, v.location, 'vehicle']);
    rows.push([v.id, label(v.status), v.location ? t('liveNow', age(v.location_recorded)) : t('noLivePosition'), v.location ? 'green' : 'warn']);
  }
  const grid = el('div', '', 'board');
  const mapCard = panel(t('vFleetMap'), '⌖');
  const listCard = panel(t('fleetList'), '🚑');
  grid.append(mapCard, listCard);
  container.append(grid);
  if (!pins.length) mapCard.append(el('p', t('fleetMapEmpty'), 'muted'));
  else if (!tileConfig?.tiles) mapCard.append(el('p', t('noTiles'), 'muted'));
  else {
    const points = pins.map(p => p[1]);
    if (!fleetMapState) {
      const view = fitView(points);
      fleetMapState = tileMap(view.center, view.zoom);
    }
    mapCard.append(fleetMapState.root);
    fleetMapState.setPins(pins);
  }
  if (!rows.length) listCard.append(el('p', t('fleetListEmpty'), 'muted'));
  for (const [name, state, gps, tone] of rows) {
    const row = el('div', '', 'suggest');
    const left = el('div'); left.append(el('strong', name), el('div', state, 'muted small'));
    row.append(left, chip(gps, tone));
    listCard.append(row);
  }
}
const age = recorded => Math.max(0, Math.round(Date.now() / 1000 + clockOffset - recorded));

/* ---------- Driver ---------- */
let gpsTimer = null, gpsBusy = false, gpsMessage = t('locOff');
function publishDriverFix(base, id) {
  const currentJob = latestJobs[0];
  const trip = trackingStates.includes(currentJob?.status) ? currentJob.assignment : null;
  if (!token || generation !== id || gpsBusy || gpsWatch === null || (currentJob && !trip)) return;
  const sharing = gpsWatch, currentToken = token;
  gpsBusy = true;
  navigator.geolocation.getCurrentPosition(async p => {
    try {
      if (!token || token !== currentToken || generation !== id || gpsWatch !== sharing ||
          (trip ? !latestJobs.some(j => j.assignment?.id === trip.id && trackingStates.includes(j.status))
                : latestJobs.length > 0)) return;
      await api(base + (trip ? '/jobs/' + trip.id + '/location' : '/availability-location'), 'POST',
        {lat: p.coords.latitude, lng: p.coords.longitude, accuracy: Math.min(20000, p.coords.accuracy), observed_at: Math.floor(p.timestamp / 1000)});
      gpsMessage = t('locShared', fmtTime(new Date()));
    } catch (e) { gpsMessage = e.message; }
    finally { gpsBusy = false; if (id === generation) updateGpsMessage(); }
  }, error => {
    gpsBusy = false;
    gpsMessage = error.code === 1 ? t('locDenied') : t('locNoFix');
    if (id === generation) updateGpsMessage();
  }, {enableHighAccuracy: true, maximumAge: 0, timeout: 7500});
}
function updateGpsMessage() { const n = get('gps-status'); if (n) n.textContent = gpsMessage; }

function driverPanels(container, base, jobs) {
  if (!base) { container.append(el('p', t('loading'), 'muted')); return; }
  container.append(hero(null));
  const card = panel(t('locTitle'), '⌖');
  card.querySelector('.panel-head').append(chip(gpsWatch === null ? t('locOff').replace(/।|\.$/, '') : '● ' + t('locTitle'), gpsWatch === null ? '' : 'green'));
  const toggle = action(gpsWatch === null ? t('locStart') : t('locStop'), async () => {
    if (gpsWatch !== null) { stopGPS(); return; }
    if (!window.isSecureContext || !navigator.geolocation) throw new Error(t('locHttps'));
    const id = generation;
    gpsMessage = t('locWaiting');
    gpsWatch = Symbol();
    gpsTimer = setInterval(() => publishDriverFix(base, id), 8000);
    publishDriverFix(base, id);
  }, gpsWatch === null ? 'primary-btn' : 'danger-btn');
  const statusLine = el('p', gpsMessage, 'muted'); statusLine.id = 'gps-status';
  statusLine.setAttribute('role', 'status');
  card.append(el('p', t('locHelp'), 'muted'), toggle, statusLine);
  container.append(card, pushCard(base));
  if (view === 'location') return;
  const head = el('div', '', 'section-title'); head.append(el('h2', t('vTrips')));
  container.append(head);
  const linkedOffer = new URLSearchParams(location.hash.slice(1)).get('offer');
  if (linkedOffer && !jobs.some(j => j.assignment?.id === linkedOffer)) container.append(el('p', t('offerExpired'), 'banner error'));
  if (!jobs.length) container.append(el('p', t('noJobs'), 'muted'));
  for (const j of jobs) {
    const p = panel('', '');
    p.classList.add('request', j.status);
    const h = el('div', '', 'panel-head'), tl = el('div', '', 'title');
    tl.append(el('h3', t('request') + ' ' + j.id), statusChip(j.status)); h.append(tl); p.append(h);
    p.append(facts([
      [t('ambulance'), j.assignment?.ambulance_id],
      [t('patientContact'), j.patient ? phoneLink(j.patient.phone) : undefined],
      [t('emergency'), j.patient ? TEXT[lang].em[j.patient.emergency] || t('notSupplied') : undefined],
      [t('address'), j.patient ? j.patient.address || t('useCoords') : undefined],
      [t('note'), j.patient ? j.patient.note || t('notSupplied') : undefined],
      [t('destination'), j.destination ? j.destination.name : undefined],
    ]));
    const links = el('div', '', 'row');
    if (j.patient) links.append(mapLink(j.patient));
    if (j.destination?.pin) links.append(mapLink(j.destination.pin, t('openHospital')));
    p.append(links);
    const send = (a, reason = '') => api(base + '/jobs/' + j.assignment.id, 'POST', {action: a, reason});
    const acts = el('div', '', 'actions');
    if (j.status === 'awaiting_driver') {
      acts.append(action(t('accept'), () => send('accept')));
      const reason = el('input'); reason.placeholder = t('rejectReason'); reason.maxLength = 200;
      reason.setAttribute('aria-label', t('rejectReason'));
      acts.append(reason, action(t('reject'), async () => {
        if (!reason.value.trim()) throw new Error(t('enterReason'));
        await send('reject', reason.value.trim());
      }, 'ghost-btn'));
    }
    if (j.status === 'dispatched') acts.append(action(t('enRoute'), () => send('en_route')));
    if (j.status === 'en_route') acts.append(action(t('arrivedBtn'), () => send('arrived')));
    if (j.status === 'arrived') acts.append(action(t('onboardBtn'), () => send('onboard')));
    if (j.status === 'onboard') acts.append(action(t('completeBtn'), async () => { await send('complete'); stopGPS(); }));
    if (j.status === 'cancel_requested') acts.append(el('p', t('cancelPending'), 'banner error'));
    if (acts.childNodes.length) p.append(acts);
    container.append(p);
  }
}

/* ---------- Driver offer alerts by Web Push (free) ---------- */
const driverBase = () => '/sos/driver/' + encodeURIComponent(current().org_id);
const pushSupported = () => window.isSecureContext && 'serviceWorker' in navigator && 'PushManager' in window && 'Notification' in window;
function keyBytes(text) {
  const raw = atob(text.replace(/-/g, '+').replace(/_/g, '/') + '='.repeat((4 - text.length % 4) % 4));
  return Uint8Array.from(raw, c => c.charCodeAt(0));
}
async function pushRegistration() {
  await navigator.serviceWorker.register('/sos/portal-sw.js', {scope: '/sos/'});
  return navigator.serviceWorker.ready;
}
async function enablePush(base) {
  if (await Notification.requestPermission() !== 'granted') throw new Error(t('pushNoPermission'));
  const reg = await pushRegistration();
  const {public_key} = await api('/sos/push/key');
  let sub = await reg.pushManager.getSubscription();
  if (!sub) sub = await reg.pushManager.subscribe({userVisibleOnly: true, applicationServerKey: keyBytes(public_key)});
  await api(base + '/push', 'POST', sub.toJSON());
}
async function removePush(base) {
  if (!pushSupported()) return;
  const reg = await navigator.serviceWorker.getRegistration('/sos/');
  const sub = await reg?.pushManager.getSubscription();
  if (!sub) return;
  await api(base + '/push/remove', 'POST', {endpoint: sub.endpoint}).catch(() => {});
  await sub.unsubscribe();
}
function pushCard(base) {
  const card = panel(t('pushTitle'), '🔔');
  const state = el('div', '', 'row');
  state.append(el('p', t('loading'), 'muted'));
  card.append(el('p', t('pushHelp'), 'muted'), state);
  const id = generation;
  (async () => {
    if (!pushSupported()) return [el('p', t('pushUnsupported'), 'banner error')];
    if (Notification.permission === 'denied') return [el('p', t('pushDenied'), 'banner error')];
    const reg = await navigator.serviceWorker.getRegistration('/sos/');
    const sub = await reg?.pushManager.getSubscription();
    if (sub && Notification.permission === 'granted') {
      // Re-register quietly in case the server no longer knows this phone.
      if (!(await api(base + '/push')).devices) await api(base + '/push', 'POST', sub.toJSON());
      return [chip('✓ ' + t('pushOn'), 'green'),
        action(t('pushTest'), async () => {
          const result = await api(base + '/push/test', 'POST');
          notice(t('pushTestSent', result.sent, result.devices));
        }, 'soft-btn', false),
        action(t('pushOff'), async () => { await removePush(base); last = ''; render(); }, 'ghost-btn', false)];
    }
    return [action(t('pushEnable'), async () => { await enablePush(base); last = ''; render(); }, 'primary-btn', false)];
  })().then(nodes => { if (id === generation) state.replaceChildren(...nodes); },
    e => { if (id === generation) state.replaceChildren(el('p', e.message, 'banner error')); });
  return card;
}

/* ---------- Management: ambulances, drivers, organization ---------- */
// These views load on demand and are not redrawn by the 4-second board refresh,
// so a half-filled form is never wiped.
let mgmtRows = [];
function filterManagement() {
  const q = get('dispatch-search').value.trim().toLowerCase();
  for (const [row, text] of mgmtRows) row.hidden = q && !text.toLowerCase().includes(q);
}
function table(headers) {
  const wrap = el('div', '', 'table-wrap'), tbl = el('table'), head = el('tr'), body = el('tbody');
  for (const h of headers) head.append(el('th', h));
  const thead = el('thead'); thead.append(head);
  tbl.append(thead, body); wrap.append(tbl);
  return [wrap, body];
}
function cell(...nodes) { const td = el('td'); td.append(...nodes); return td; }

async function ambulancesView(block) {
  const id = generation, viewAt = view, base = partnerBase();
  block.append(pageTitle('vAmbulances'), el('p', t('loading'), 'muted'));
  let vehicles, drivers;
  try { [vehicles, drivers] = await Promise.all([api(base + '/vehicles'), api(base + '/drivers')]); }
  catch (e) { if (id === generation && view === viewAt) block.lastChild.textContent = e.message; return; }
  if (id !== generation || view !== viewAt) return;
  block.lastChild.remove();
  const live = new Map((lastBoard?.fleet || []).map(v => [v.id, v]));
  const formHolder = el('div');
  const head = el('div', '', 'section-title');
  const addBtn = el('button', '+ ' + t('addAmbulance'), 'primary-btn'); addBtn.type = 'button';
  addBtn.onclick = () => vehicleForm(formHolder, drivers, vehicles, null);
  head.append(el('p', t('vehicleHelp'), 'muted'), addBtn);
  block.append(head, formHolder);
  if (!vehicles.length) { block.append(el('p', t('noVehicles'), 'muted')); return; }
  const [wrap, body] = table([t('ambulance'), t('registration'), t('category'), t('equipment'), t('driver'), t('status'), t('gps'), t('actions')]);
  mgmtRows = [];
  const states = ['available', 'offline', 'out_of_service', 'busy'];
  for (const v of vehicles) {
    const tr = el('tr'), fleet = live.get(v.id), statusNow = fleet?.status || v.status;
    const loc = fleet?.location ? coords(fleet.location) : t('noFix');
    const signal = el('div');
    signal.append(el('span', loc, 'small'));
    if (fleet?.auto_offline) signal.append(el('br'), chip(t('autoOffline'), 'danger'));
    else if (fleet?.last_signal && statusNow === 'available')
      signal.append(el('br'), el('span', t('signalAgo', Math.floor((Date.now() / 1000 + clockOffset - fleet.last_signal) / 60)), 'small muted'));
    const acts = el('div', '', 'row');
    const edit = el('button', t('edit'), 'soft-btn'); edit.type = 'button';
    edit.onclick = () => { vehicleForm(formHolder, drivers, vehicles, v); formHolder.scrollIntoView({behavior: 'smooth'}); };
    acts.append(edit);
    if (lastBoard?.enabled && states.includes(statusNow)) {
      const s = el('select'); s.setAttribute('aria-label', t('availability') + ' ' + v.id);
      for (const a of states) { const o = el('option', label(a)); o.value = a; o.selected = a === statusNow; s.append(o); }
      acts.append(s, action(t('update'), async () => {
        await api(boardBase + '/fleet/' + v.id, 'POST', {status: s.value});
        notice(t('saved')); last = ''; await refresh(); render();
      }, 'ghost-btn', false));
    }
    const driverCell = v.driver ? [el('span', v.driver.name), el('br'), phoneLink(v.driver.phone)] : [el('span', t('notRecorded'), 'muted')];
    if (v.driver && !v.driver_active) driverCell.push(el('br'), chip(t('inactive'), 'danger'));
    tr.append(cell(el('strong', v.id)), cell(v.registration || ''), cell(catName(v.category)),
      cell(v.equipment.map(eqName).join(', ') || t('notSpecified')), cell(...driverCell),
      cell(statusChip(statusNow)), cell(signal), cell(acts));
    body.append(tr);
    mgmtRows.push([tr, [v.id, v.registration, v.driver?.name, v.category, label(statusNow)].join(' ')]);
  }
  block.append(wrap);
  filterManagement();
}
function vehicleForm(holder, drivers, vehicles, vehicle) {
  const form = el('form', '', 'panel');
  form.append(el('h3', vehicle ? t('editAmbulance') + ' · ' + vehicle.id : t('addAmbulance')));
  const two = el('div', '', 'two');
  const reg = input('registration', {required: true, minLength: 3, maxLength: 45, value: vehicle?.registration || ''});
  const cat = el('select'); cat.name = 'category';
  for (const c of ['basic', 'advanced', 'neonatal']) { const o = el('option', catName(c)); o.value = c; o.selected = c === vehicle?.category; cat.append(o); }
  two.append(field(t('registration'), reg), field(t('category'), cat));
  const eqBox = el('fieldset', '', 'panel-plain'); eqBox.append(el('legend', t('equipment')));
  for (const e of ['oxygen', 'stretcher', 'monitor', 'ventilator', 'neonatal']) {
    const l = el('label', '', 'check'), c = input('equipment', {type: 'checkbox', value: e, checked: !!vehicle?.equipment.includes(e)});
    l.append(c, el('span', eqName(e))); eqBox.append(l);
  }
  const drv = el('select'); drv.name = 'driver_id'; drv.required = true;
  const taken = new Set(vehicles.filter(v => v.id !== vehicle?.id).map(v => v.driver_id));
  const free = drivers.filter(d => d.active && !taken.has(d.id));
  const ph = el('option', t('chooseDriver')); ph.value = ''; drv.append(ph);
  for (const d of free) { const o = el('option', d.name + ' · ' + (d.phone || '')); o.value = d.id; o.selected = d.id === vehicle?.driver_id; drv.append(o); }
  const notes = input('notes', {tag: 'textarea', maxLength: 250, value: vehicle?.notes || ''});
  form.append(two, eqBox, field(t('driver'), drv));
  if (!free.length) form.append(el('p', t('noFreeDriver'), 'banner error'));
  form.append(field(t('notes'), notes));
  const row = el('div', '', 'row');
  const save = el('button', t('save'), 'primary-btn'); save.type = 'submit';
  const cancel = el('button', t('cancel'), 'soft-btn'); cancel.type = 'button'; cancel.onclick = () => holder.replaceChildren();
  row.append(save, cancel); form.append(row);
  form.onsubmit = async e => {
    e.preventDefault();
    save.disabled = true;
    const body = {registration: reg.value.trim(), category: cat.value, driver_id: drv.value, notes: notes.value.trim(),
      equipment: [...form.querySelectorAll('input[name=equipment]:checked')].map(c => c.value)};
    try {
      const base = partnerBase();
      if (vehicle) await api(base + '/vehicles/' + encodeURIComponent(vehicle.id), 'PUT', body);
      else await api(base + '/vehicles', 'POST', body);
      notice(t('saved')); last = ''; await refresh(); render();
    } catch (err) { notice(err.message, true); }
    finally { save.disabled = false; }
  };
  holder.replaceChildren(form);
  reg.focus();
}

async function driversView(block) {
  const id = generation, viewAt = view, base = partnerBase();
  block.append(pageTitle('vDrivers'));
  const form = el('form', '', 'panel');
  form.append(el('h3', '+ ' + t('addDriver')));
  const two = el('div', '', 'two');
  const name = input('name', {required: true, minLength: 2, maxLength: 120, autocomplete: 'off'});
  const phone = input('phone', {type: 'tel', required: true, maxLength: 20, autocomplete: 'off', placeholder: '01XXXXXXXXX'});
  if (sandbox) phone.placeholder = '0170000000X';
  two.append(field(t('driverName'), name), field(t('mobile'), phone));
  const add = el('button', t('addDriver'), 'primary-btn'); add.type = 'submit';
  form.append(two, add);
  form.onsubmit = async e => {
    e.preventDefault(); add.disabled = true;
    try {
      const made = await api(base + '/drivers', 'POST', {name: name.value.trim(), phone: phone.value.trim()});
      form.reset();
      notice(t('saved'));
      await showSecret(t('driverCreated'), made.login, made.password);
      render();
    } catch (err) { notice(err.message, true); }
    finally { add.disabled = false; }
  };
  block.append(form);
  const listHolder = el('div'); listHolder.append(el('p', t('loading'), 'muted'));
  block.append(listHolder);
  let drivers;
  try { drivers = await api(base + '/drivers'); }
  catch (e) { if (id === generation && view === viewAt) listHolder.replaceChildren(el('p', e.message, 'banner error')); return; }
  if (id !== generation || view !== viewAt) return;
  if (!drivers.length) { listHolder.replaceChildren(el('p', t('noDrivers'), 'muted')); return; }
  const [wrap, body] = table([t('driverName'), t('mobile'), t('vehicle'), t('status'), t('actions')]);
  mgmtRows = [];
  for (const d of drivers) {
    const tr = el('tr');
    const st = el('div', '', 'row');
    st.append(chip(d.active ? t('active') : t('inactive'), d.active ? 'green' : 'danger'));
    if (d.password_pending) st.append(chip(t('pwPending'), 'warn'));
    const acts = el('div', '', 'row');
    acts.append(action(t('resetPw'), async () => {
      if (!await ask(t('resetConfirm'))) return;
      const made = await api(base + '/drivers/' + encodeURIComponent(d.id) + '/reset-password', 'POST');
      await showSecret(t('resetPw'), made.login, made.password);
      render();
    }, 'soft-btn', false));
    acts.append(action(d.active ? t('deactivate') : t('activate'), async () => {
      if (!await ask(d.active ? t('deactivateConfirm') : t('activateConfirm'), d.active)) return;
      await api(base + '/drivers/' + encodeURIComponent(d.id) + '/active?active=' + !d.active, 'POST');
      notice(t('saved')); last = ''; render(); refresh();
    }, d.active ? 'danger-btn' : 'ghost-btn', false));
    tr.append(cell(el('strong', d.name || '')), cell(phoneLink(d.phone)), cell(d.vehicle_id || '—'), cell(st), cell(acts));
    body.append(tr);
    mgmtRows.push([tr, [d.name, d.phone, d.vehicle_id].join(' ')]);
  }
  listHolder.replaceChildren(wrap);
  filterManagement();
}

async function organizationView(block) {
  const id = generation, viewAt = view, base = partnerBase();
  block.append(pageTitle('vOrganization'), el('p', t('loading'), 'muted'));
  let org;
  try { org = await api(base + '/profile'); }
  catch (e) { if (id === generation && view === viewAt) block.lastChild.textContent = e.message; return; }
  if (id !== generation || view !== viewAt) return;
  block.lastChild.remove();
  const grid = el('div', '', 'board');
  const form = el('form', '', 'panel');
  form.append(el('h3', t('orgProfile')), el('p', t('profileHelp'), 'muted'));
  const name = input('name', {required: true, minLength: 2, maxLength: 120, value: (org.name || '').replace(/^TEST · /, '')});
  const address = input('address', {required: true, minLength: 4, maxLength: 220, value: org.address || ''});
  const phone = input('phone', {type: 'tel', required: true, maxLength: 20, value: org.phone || (sandbox ? '01700000000' : '')});
  const two = el('div', '', 'two');
  const lat = input('lat', {type: 'number', step: 'any', min: -90, max: 90, required: true, value: org.lat ?? ''});
  const lng = input('lng', {type: 'number', step: 'any', min: -180, max: 180, required: true, value: org.lng ?? ''});
  two.append(field(t('lat'), lat), field(t('lng'), lng));
  const locBtn = el('button', t('useLocation'), 'ghost-btn'); locBtn.type = 'button'; locBtn.onclick = () => fillLocation(form);
  const save = el('button', t('save'), 'primary-btn'); save.type = 'submit';
  form.append(field(t('orgName'), name), field(t('dispatchAddress'), address), field(t('opsPhone'), phone), two, locBtn, save);
  form.onsubmit = async e => {
    e.preventDefault(); save.disabled = true;
    try {
      await api(base + '/profile', 'PUT', {name: name.value.trim(), address: address.value.trim(), phone: phone.value.trim(),
        lat: Number(lat.value), lng: Number(lng.value)});
      notice(t('saved'));
      permissions = await api('/sos/roles');
      render();
    } catch (err) { notice(err.message, true); }
    finally { save.disabled = false; }
  };
  const side = panel(org.name || org.id, '🏥');
  const chips = el('div', '', 'row');
  if (org.verified) chips.append(chip('✓ ' + t('verified'), 'green'));
  if (org.sandbox) chips.append(chip(t('sandbox'), 'warn'));
  side.append(chips, facts([[t('orgId'), org.id], [t('drivers'), String(org.counts.drivers)], [t('vehicles'), String(org.counts.vehicles)],
    [t('location'), coords(org)]]));
  grid.append(form, side);
  block.append(grid);
  if (current().role === 'operator') autopilotPanel(block, id, viewAt);
}

/* ---------- Autopilot (rules, not a language model) ---------- */
const operatorBase = () => '/sos/operator/' + encodeURIComponent(current().org_id);
async function autopilotPanel(block, id, viewAt) {
  const base = operatorBase();
  let cfg;
  try { cfg = await api(base + '/autopilot'); } catch (e) { notice(e.message, true); return; }
  if (id !== generation || view !== viewAt) return;
  const card = panel(t('apTitle'), '⚙');
  card.id = 'autopilot';
  card.classList.add('section-gap');
  const body = el('div');
  card.append(body);
  const save = async next => {
    if (next.mode === 'full' && cfg.mode !== 'full' && !(await ask(t('apFullConfirm')))) return;
    try { cfg = await api(base + '/autopilot', 'PUT', next); notice(t('apSaved')); last = ''; draw(); }
    catch (e) { notice(e.message, true); }
  };
  const pills = (text, values, key, fmt) => {
    const row = el('div', '', 'row ap-pills');
    row.append(el('span', text));
    for (const v of values) {
      const b = el('button', fmt(v), 'chip-button' + (cfg[key] === v ? ' on' : ''));
      b.type = 'button'; b.setAttribute('aria-pressed', String(cfg[key] === v));
      b.onclick = () => save({...cfg, [key]: v});
      row.append(b);
    }
    return row;
  };
  function draw() {
    body.replaceChildren();
    const modes = el('div', '', 'ap-modes');
    modes.setAttribute('role', 'radiogroup'); modes.setAttribute('aria-label', t('apTitle'));
    for (const m of ['off', 'backup', 'full']) {
      const b = el('button', '', 'ap-mode' + (cfg.mode === m ? ' on' : ''));
      b.type = 'button'; b.setAttribute('role', 'radio'); b.setAttribute('aria-checked', String(cfg.mode === m));
      b.append(el('strong', TEXT[lang].apMode[m]), el('span', TEXT[lang].apModeHelp[m], 'muted small'));
      b.onclick = () => { if (cfg.mode !== m) save({...cfg, mode: m}); };
      modes.append(b);
    }
    body.append(modes);
    if (cfg.mode === 'backup') body.append(pills(t('apWaitLabel'), [15, 30, 45, 60], 'wait', n => t('apSeconds', n)));
    if (cfg.mode !== 'off') body.append(pills(t('apMaxKm'), [5, 10, 15, 25], 'max_km', n => t('apKm', n)));
    const cols = el('div', '', 'grid section-gap');
    const rules = el('div'), human = el('div', '', 'ap-human');
    const ol = el('ol', '', 'ap-rules');
    TEXT[lang].apRules.forEach(text => ol.append(el('li', text)));
    rules.append(el('h4', t('apRulesTitle')), ol);
    const ul = el('ul');
    TEXT[lang].apHuman.forEach(text => ul.append(el('li', text)));
    human.append(el('h4', t('apHumanTitle')), ul);
    cols.append(rules, human);
    body.append(cols, el('p', t('apFree'), 'muted small'));
  }
  draw();
  block.append(card);
}
function autopilotLog(r) {
  const log = r.autopilot?.log || [];
  if (!log.length) return null;
  const box = el('details', '', 'ap-log');
  box.open = r.status === 'queued' || r.status === 'awaiting_driver';
  box.append(el('summary', t('apLogTitle')));
  for (const x of log) {
    const line = x.kind === 'assigned'
      ? t('apLogAssigned', x.vehicle, x.km, x.basis === 'road') +
        (x.others?.length ? ' · ' + t('apLogOthers') + ': ' + x.others.map(o => o.vehicle + ' ' + t('apKm', o.km)).join(', ') : '')
      : t('apLogHuman') + ': ' + (TEXT[lang].apHeld[x.reason] || x.reason);
    box.append(el('p', fmtDate(new Date(x.at * 1000)) + ' · ' + line, 'muted small'));
  }
  return box;
}

/* ---------- New-request alerts (operator) ---------- */
// An alert keeps sounding until the operator interacts with the request list. Muting
// silences only the sound; the banner, the bell and the flashing tab title remain.
let audioCtx = null, muted = sessionStorage.getItem('medai-portal-mute') === '1';
let alertKeys = [], acked = new Set(), announced = new Set(), alertTick = 0;
const baseTitle = document.title;
function unlockAudio() {
  try {
    if (!audioCtx) audioCtx = new (window.AudioContext || window.webkitAudioContext)();
    if (audioCtx.state === 'suspended') audioCtx.resume();
  } catch (_) { audioCtx = null; }
}
function beep() {
  if (!audioCtx || audioCtx.state !== 'running') return;
  const start = audioCtx.currentTime;
  [[880, 0], [660, .28]].forEach(([freq, at]) => {
    const osc = audioCtx.createOscillator(), gain = audioCtx.createGain();
    osc.frequency.value = freq; osc.type = 'square';
    gain.gain.setValueAtTime(.0001, start + at);
    gain.gain.exponentialRampToValueAtTime(.25, start + at + .02);
    gain.gain.exponentialRampToValueAtTime(.0001, start + at + .25);
    osc.connect(gain).connect(audioCtx.destination);
    osc.start(start + at); osc.stop(start + at + .26);
  });
}
const pendingAlerts = () => token && current() ? alertKeys.filter(k => !acked.has(k)).length : 0;
const isDriver = () => current()?.role === 'driver';
function updateAlertUi() {
  const n = pendingAlerts(), banner = get('alert-banner');
  banner.hidden = !n;
  if (n) banner.textContent = (isDriver() ? t('offerBanner') : t('alertBanner', n)) + (muted ? ' ' + t('alertMuted') : '');
  const s = get('sound-btn');
  s.textContent = muted ? '🔇' : '🔊';
  s.setAttribute('aria-pressed', String(muted));
  s.setAttribute('aria-label', muted ? t('soundOff') : t('soundOn'));
  s.title = muted ? t('soundOff') : t('soundOn');
  if (!n && document.title !== baseTitle) document.title = baseTitle;
}
function acknowledge() {
  if (get('app').hidden || document.visibilityState !== 'visible' || !['dashboard', 'requests', 'trips'].includes(view)) return;
  alertKeys.forEach(k => acked.add(k));
  updateAlertUi();
}
function trackAlerts(keys, desktop) {
  alertKeys = keys;
  const fresh = alertKeys.filter(k => !announced.has(k));
  fresh.forEach(k => announced.add(k));
  if (desktop && fresh.length && 'Notification' in window && Notification.permission === 'granted' && (document.hidden || !document.hasFocus())) {
    try {
      const note = new Notification(t('notifyTitle'), {body: t('notifyBody'), tag: 'medai-sos', renotify: true, requireInteraction: true});
      note.onclick = () => { window.focus(); go('requests'); note.close(); };
    } catch (_) { /* the banner, sound and title still alert */ }
  }
  updateAlertUi();
}
function clearAlerts() { alertKeys = []; acked = new Set(); announced = new Set(); updateAlertUi(); }
document.addEventListener('pointerdown', () => { unlockAudio(); acknowledge(); }, true);
document.addEventListener('keydown', () => { unlockAudio(); acknowledge(); }, true);
get('sound-btn').onclick = () => {
  muted = !muted;
  sessionStorage.setItem('medai-portal-mute', muted ? '1' : '0');
  updateAlertUi();
};
setInterval(() => {
  const n = pendingAlerts();
  if (!n) return;
  alertTick++;
  document.title = alertTick % 2 ? '🚨 ' + (isDriver() ? t('offerTitle') : t('titleAlert', n)) : baseTitle;
  if (!muted && alertTick % 2) {
    beep();
    if (isDriver() && navigator.vibrate) navigator.vibrate([400, 150, 400]);
  }
}, 1500);

/* ---------- Polling ---------- */
const activeStates = ['queued', 'awaiting_driver', 'dispatched', 'en_route', 'arrived', 'onboard', 'cancel_requested'];
const trackingStates = ['dispatched', 'en_route', 'arrived', 'onboard'];
function setConn(text, stale) {
  const c = get('conn');
  c.textContent = text;
  c.className = 'chip conn' + (stale ? ' danger' : sandbox ? ' warn' : '');
}
async function refresh() {
  if (!token || running) return;
  const p = current(); if (!p) return;
  const id = generation; running = true;
  try {
    const base = '/sos/' + p.role + '/' + encodeURIComponent(p.org_id);
    const payload = await api(base + (p.role === 'operator' ? '/board' : '/jobs'), p.role === 'operator' ? 'POST' : 'GET');
    if (id !== generation || !token) return;
    boardBase = base;
    setConn((sandbox ? t('sandbox') + ' · ' : '') + t('connected', fmtTime(new Date())), false);
    if (get('app-notice').classList.contains('error') && get('app-notice').textContent.startsWith(t('staleMsg'))) clearNotice();
    if (p.role === 'operator') {
      const {server_time, ...board} = payload;
      if (Number.isFinite(server_time)) clockOffset = server_time - Date.now() / 1000;
      if (!board.enabled) notice(t('intakeOff') + '. ' + t('intakeOffHelp'), true);
      // A request that returns to the queue (new deadline) alerts again.
      trackAlerts(board.requests.filter(r => r.status === 'queued').map(r => r.id + '@' + r.deadline), true);
      setBell(board.requests.filter(r => r.status === 'queued').length);
      const serialized = JSON.stringify(board);
      if (serialized === last) return;
      last = serialized;
      lastBoard = board;
      if (isBoardView()) redrawBoard();
    } else {
      trackAlerts(payload.filter(j => j.status === 'awaiting_driver').map(j => j.assignment?.id || j.id), false);
      const serialized = JSON.stringify(payload) + String(gpsWatch !== null);
      if (serialized === last) return;
      last = serialized;
      const oldTrip = latestJobs.find(j => trackingStates.includes(j.status))?.assignment?.id;
      latestJobs = payload;
      const trip = payload.find(j => trackingStates.includes(j.status))?.assignment?.id;
      if (oldTrip && !trip) stopGPS();
      if (trip && trip !== oldTrip && gpsWatch !== null) publishDriverFix(base, id);
      render();
    }
  } catch (e) {
    if (id === generation) {
      if (e.status === 401) { reset(); notice(t('sessionExpired'), true); }
      else { setConn(t('stale'), true); notice(t('staleMsg') + e.message, true); }
    }
  } finally { running = false; }
}
function updateDeadlines() {
  document.querySelectorAll('[data-response-deadline]').forEach(node => {
    const seconds = Math.max(0, Math.ceil(Number(node.dataset.responseDeadline) - Date.now() / 1000 - clockOffset));
    node.textContent = seconds ? t('secondsLeft', seconds) : t('windowEnded');
  });
  document.querySelectorAll('[data-autopilot-at]').forEach(node => {
    const seconds = Math.max(0, Math.ceil(Number(node.dataset.autopilotAt) - Date.now() / 1000 - clockOffset));
    node.textContent = seconds ? t('apWillAct', seconds) : t('apActingNow');
  });
}
setInterval(refresh, 4000);
setInterval(updateDeadlines, 1000);

/* ---------- Start ---------- */
applyTheme();
applyLanguage();
showGate('login');
api('/sos/config').then(config => {
  tileConfig = config.map;
  sandbox = config.mode === 'sandbox';
  if (sandbox) {
    get('gate-call').hidden = true;
    get('side-call').hidden = true;
    get('signup-help').textContent = t('signupSandbox');
    if (!token) notice(t('sandboxGate'));
  }
}).catch(e => notice(t('settingsFailed') + e.message, true)).finally(resumeSession);
async function resumeSession() {
  let saved = '';
  try { saved = localStorage.getItem(SESSION_KEY) || ''; } catch (_) {}
  if (!saved || token) return;
  token = saved;
  try { await afterSignIn(); }
  catch (e) {
    if (e.status === 401) { reset(); notice(t('sessionExpired'), true); }
    else { token = ''; showGate('login'); notice(e.message, true); }
  }
}
window.addEventListener('hashchange', () => {
  if (token && current()?.role === 'driver') { last = ''; go('trips'); refresh(); }
});
