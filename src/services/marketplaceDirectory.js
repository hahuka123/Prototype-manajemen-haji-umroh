export function filterPublicTravels(travels = [], search = '') {
  const query = String(search || '').trim().toLowerCase();
  if (!query) return travels || [];

  return (travels || []).filter(travel => [
    travel.name,
    travel.description,
    travel.address,
    travel.ppiu_number,
    travel.pihk_number
  ].some(value => String(value || '').toLowerCase().includes(query)));
}

export function packagesForTravel(packages = [], travelId) {
  if (!travelId) return [];
  return (packages || []).filter(pkg => pkg.travel_id === travelId);
}
