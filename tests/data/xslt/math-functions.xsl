<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:math="http://www.w3.org/2005/xpath-functions/math" exclude-result-prefixes="math">
<!-- the functions of the math namespace in a stylesheet: computed values,
     function-available() and use-when on them -->
<xsl:template match="/">
  <out>
    <pi><xsl:value-of select="math:pi()"/></pi>
    <sqrt><xsl:value-of select="for $v in doc/v return math:sqrt($v)"/></sqrt>
    <pow><xsl:value-of select="math:pow(2, 10), math:pow(doc/v[1], 0.5)"/></pow>
    <trig><xsl:value-of select="math:sin(1), math:cos(1), math:tan(1), math:atan2(1, -1)"/></trig>
    <log><xsl:value-of select="math:log(10), math:log10(1000), math:exp(1), math:exp10(2)"/></log>
    <arc><xsl:value-of select="math:asin(0.5), math:acos(0.5), math:atan(1)"/></arc>
    <round><xsl:value-of select="format-number(math:sqrt(2), '0.000')"/></round>
    <available><xsl:value-of select="function-available('math:sin'), function-available('math:sin', 1),
      function-available('math:sin', 2), function-available('math:pi', 0), function-available('math:nope')"/></available>
    <when xsl:use-when="function-available('math:sqrt')">yes</when>
    <when2 xsl:use-when="function-available('math:nope')">no</when2>
    <empty><xsl:value-of select="count(math:sqrt(doc/none))"/></empty>
    <pattern><xsl:apply-templates select="doc/a" mode="p"/></pattern>
  </out>
</xsl:template>
<!-- a numeric predicate after one that fails on the first a: the second
     a must not move up to position 1 -->
<xsl:template match="a[if (@k = '1') then error() else true()][math:sqrt(@k - 1)]" mode="p">hit</xsl:template>
<xsl:template match="a" mode="p">-</xsl:template>
</xsl:stylesheet>
