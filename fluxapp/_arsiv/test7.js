const supabaseUrl = "https://ybzgbirvpaeagktcxica.supabase.co/rest/v1/";
const key = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InliemdiaXJ2cGFlYWdrdGN4aWNhIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc2OTU1MDQzOCwiZXhwIjoyMDg1MTI2NDM4fQ.5rloFL7QN0g3k0jl-4Ixy5Bn0tzu59gdUppJden5sRA";

async function run() {
    const rpRes = await fetch(supabaseUrl + "room_participants?limit=1", {
        headers: { 'apikey': key, 'Authorization': 'Bearer ' + key }
    });
    console.log("RP:", await rpRes.text());

    const msgRes = await fetch(supabaseUrl + "messages?limit=1", {
        headers: { 'apikey': key, 'Authorization': 'Bearer ' + key }
    });
    console.log("MSG:", await msgRes.text());

    const notifRes = await fetch(supabaseUrl + "notifications?limit=1", {
        headers: { 'apikey': key, 'Authorization': 'Bearer ' + key }
    });
    console.log("NOTIF:", await notifRes.text());
}
run();
