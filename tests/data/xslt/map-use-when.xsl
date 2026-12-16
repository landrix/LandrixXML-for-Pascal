<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:xs="http://www.w3.org/2001/XMLSchema" xmlns:f="urn:f"
  xmlns:map="http://www.w3.org/2005/xpath-functions/map"
  xmlns:array="http://www.w3.org/2005/xpath-functions/array"
  exclude-result-prefixes="xs f map array">
<!-- maps, arrays and the JSON functions in use-when -->
<xsl:variable name="v" use-when="map:size(map{}) = 0" select="1"/>
<xsl:variable name="v" use-when="map:size(map{}) = 1" select="2"/>
<xsl:template match="/"><out><xsl:value-of select="$v"/><a xsl:use-when="map{'a': 1}?a = 1">yes</a><b xsl:use-when="array:size([1, 2]) = 3">no</b><c xsl:use-when="parse-json('[1]')?1 = 1">json</c><d xsl:use-when="serialize(map{'a': 1}, map{'method': 'json'}) = '{&quot;a&quot;:1}'">ser</d><e xsl:use-when="exists(json-to-xml('[1]'))">j</e><f xsl:use-when="random-number-generator(1)?number lt 1">r</f></out></xsl:template>
</xsl:stylesheet>
