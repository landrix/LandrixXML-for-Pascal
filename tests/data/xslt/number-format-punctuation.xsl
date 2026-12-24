<?xml version="1.0" encoding="UTF-8"?>
<!-- xsl:number: characters outside ASCII that are no letters or digits
     are punctuation of the format like the ASCII ones -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
  <xsl:output method="text" encoding="UTF-8"/>
  <xsl:template match="/">
    <xsl:number value="3" format="§ 1"/><xsl:text>&#10;</xsl:text>
    <xsl:number value="3, 4" format="«1–a»"/><xsl:text>&#10;</xsl:text>
    <xsl:number value="3, 4, 5" format="1·1"/><xsl:text>&#10;</xsl:text>
    <xsl:number value="7" format="№ 01 €"/><xsl:text>&#10;</xsl:text>
    <xsl:number value="2, 9" format="I → i"/><xsl:text>&#10;</xsl:text>
    <xsl:number value="12" format="…"/><xsl:text>&#10;</xsl:text>
    <xsl:number value="5" format="1°"/><xsl:text>&#10;</xsl:text>
    <xsl:number value="5, 6" format="A&#xA0;1"/><xsl:text>&#10;</xsl:text>
  </xsl:template>
</xsl:stylesheet>
