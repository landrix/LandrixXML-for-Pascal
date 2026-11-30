<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- an element named current-group followed by an XPath comment is a name
     test, no call of current-group() (which a pattern must not contain) -->
<xsl:template match="current-group (: a comment (: nested :) :) | current-grouping-key(: c :)">
  <hit><xsl:value-of select="name()"/></hit>
</xsl:template>
<xsl:template match="/"><out><xsl:apply-templates select="*/*"/></out></xsl:template>
</xsl:stylesheet>
