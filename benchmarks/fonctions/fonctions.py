nombres = list(range(1, 1000001))
total = 0
for tour in range(1, 21):
    petits = map(lambda x: x * tour % 1000, nombres)
    total += sum(map(lambda x: x + 1, filter(lambda x: x % 3 == 0, petits)))
print(total)
