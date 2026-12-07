#ifndef DD_SORT_CORE_H
#define DD_SORT_CORE_H

#include <algorithm>
#include <cstddef>
#include <string>
#include <vector>

namespace dd {

inline int compareSegment(const std::string&, const std::string&);
inline std::vector<std::string> splitJava(const std::string&);

struct SortRow {
    bool pending;
    std::string code;
};

inline int comparePickupCode(const std::string& a, const std::string& b) {
    const bool leftEmpty = a.empty();
    const bool rightEmpty = b.empty();
    if (leftEmpty || rightEmpty) {
        if (leftEmpty == rightEmpty) return 0;
        return leftEmpty ? 1 : -1;
    }
    if (a == b) return 0;

    const std::vector<std::string> left = splitJava(a);
    const std::vector<std::string> right = splitJava(b);
    const std::size_t shared = std::min(left.size(), right.size());
    for (std::size_t i = 0; i < shared; ++i) {
        const int result = compareSegment(left[i], right[i]);
        if (result != 0) return result;
    }
    if (left.size() != right.size())
        return left.size() < right.size() ? -1 : 1;
    return a < b ? -1 : 1;
}

inline std::vector<std::size_t> sortedIndices(const std::vector<SortRow>& rows,
                                               bool byCode) {
    std::vector<std::size_t> result(rows.size());
    for (std::size_t i = 0; i < rows.size(); ++i) result[i] = i;
    std::stable_sort(result.begin(), result.end(), [&rows, byCode](std::size_t a, std::size_t b) {
        if (rows[a].pending != rows[b].pending) return rows[a].pending;
        if (!byCode || !rows[a].pending) return false;
        return comparePickupCode(rows[a].code, rows[b].code) < 0;
    });
    return result;
}

namespace detail {
inline bool isDigits(const std::string& value) {
    if (value.empty()) return false;
    for (std::size_t i = 0; i < value.size(); ++i)
        if (value[i] < '0' || value[i] > '9') return false;
    return true;
}
inline std::string stripLeadingZeros(const std::string& value) {
    std::size_t i = 0;
    while (i + 1 < value.size() && value[i] == '0') ++i;
    return value.substr(i);
}
inline int compareSegment(const std::string& a, const std::string& b) {
    const bool na = isDigits(a), nb = isDigits(b);
    if (na && nb) {
        const std::string left = stripLeadingZeros(a), right = stripLeadingZeros(b);
        if (left.size() != right.size()) return left.size() < right.size() ? -1 : 1;
        if (left != right) return left < right ? -1 : 1;
        return 0;
    }
    if (na != nb) return na ? -1 : 1;
    if (a == b) return 0;
    return a < b ? -1 : 1;
}
inline std::vector<std::string> splitJava(const std::string& value) {
    std::vector<std::string> parts;
    std::size_t start = 0;
    for (std::size_t i = 0; i <= value.size(); ++i) {
        if (i == value.size() || value[i] == '-') {
            parts.push_back(value.substr(start, i - start));
            start = i + 1;
        }
    }
    while (!parts.empty() && parts.back().empty()) parts.pop_back();
    return parts;
}
} // namespace detail

// Keep helpers private-to-header while allowing the public comparator above to use them.
inline int compareSegment(const std::string& a, const std::string& b) { return detail::compareSegment(a, b); }
inline std::vector<std::string> splitJava(const std::string& value) { return detail::splitJava(value); }

} // namespace dd
#endif
