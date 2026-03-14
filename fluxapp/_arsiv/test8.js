const supabaseUrl = "https://ybzgbirvpaeagktcxica.supabase.co/rest/v1/";
const key = "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6InliemdiaXJ2cGFlYWdrdGN4aWNhIiwicm9sZSI6InNlcnZpY2Vfcm9sZSIsImlhdCI6MTc2OTU1MDQzOCwiZXhwIjoyMDg1MTI2NDM4fQ.5rloFL7QN0g3k0jl-4Ixy5Bn0tzu59gdUppJden5sRA";

async function run() {
    const rpcRes = await fetch(supabaseUrl + "rpc/get_policies", {
        method: 'POST',
        headers: { 'apikey': key, 'Authorization': 'Bearer ' + key }
    });
    console.log(await rpcRes.text());
}
run();
