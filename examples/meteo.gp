// Le temps qu'il fait dans une ville, demandé au site open-meteo.com, qui répond en JSON.
// gallop run examples/meteo.gp Lyon

// Seulement ce qui nous intéresse : le reste de la réponse est ignoré.
struct Ville {
    nom: string as "name";
    pays: string as "country" = "?";
    latitude: double;
    longitude: double;
}

struct Temps {
    degres: double as "temperature_2m";
    vent: double as "wind_speed_10m";
}

method(Json) demander(adresse: string) {
    let r = httpGet(adresse);
    if (r.status != 200) { throw NetworkError { message: "le site répond ${r.status}" }; }
    return parseJson(r.body);
}

method main(args: string[]) {
    let nom = if (args.length > 0) args.join(" ") else "Paris";
    try {
        let doc = demander("https://geocoding-api.open-meteo.com/v1/search?count=1&language=fr&name=${urlEncode(nom)}");
        if (doc["results"][0].isNull()) { println("« ${nom} » : ville inconnue"); return; }
        let ville = fromJson<Ville>(doc["results"][0]);

        let ici = "latitude=${ville.latitude}&longitude=${ville.longitude}";
        let reponse = demander("https://api.open-meteo.com/v1/forecast?${ici}&current=temperature_2m,wind_speed_10m");
        let temps = fromJson<Temps>(reponse["current"]);
        println("${ville.nom} (${ville.pays}) : ${temps.degres} °C, vent à ${temps.vent} km/h");
    } catch (e: NetworkError) {
        println("Pas de réponse : ${e.message}");
    } catch (e: JsonError) {
        println("Réponse incomprise : ${e.message}");
    }
}
