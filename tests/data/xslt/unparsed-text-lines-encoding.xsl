<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- unparsed-text-lines() with an encoding argument -->
<xsl:output method="text"/>
<xsl:template match="/"><xsl:value-of select="unparsed-text-lines('_text-cp1252.txt', 'windows-1252')" separator="|"/>|<xsl:value-of
  select="unparsed-text-lines('_text-cp1252.txt', 'iso-8859-15') ! string-to-codepoints(.)"/></xsl:template>
</xsl:stylesheet>
