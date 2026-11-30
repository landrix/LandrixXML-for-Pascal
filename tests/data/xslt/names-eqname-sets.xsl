<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
  xmlns:s="urn:s" exclude-result-prefixes="s">
<!-- EQNames for an attribute set and a character map, used by prefixed
     names and by EQNames in the lists of use-attribute-sets and
     use-character-maps -->
<xsl:output use-character-maps="Q{urn:s}map"/>
<xsl:character-map name="Q{urn:s}map">
  <xsl:output-character character="~" string="TILDE"/>
</xsl:character-map>
<xsl:attribute-set name="Q{urn:s}set">
  <xsl:attribute name="a">1</xsl:attribute>
</xsl:attribute-set>
<xsl:template match="/">
  <out xsl:use-attribute-sets="s:set"><in xsl:use-attribute-sets="Q{urn:s}set"/>~</out>
</xsl:template>
</xsl:stylesheet>
