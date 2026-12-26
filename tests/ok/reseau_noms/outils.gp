// Ici, ces noms sont ceux du langage.
method(Response) reponse() { return Response { status: 201 }; }
method(bool) attends() { let s = listen("localhost", 0); let c = connect("localhost", s.port); return c.port == s.port; }
