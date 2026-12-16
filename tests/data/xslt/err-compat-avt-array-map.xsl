<xsl:stylesheet version="1.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- backwards compatible processing: a map inside the first array of an
     attribute value template is FOTY0013 -->
<xsl:template match="/"><out a="{[1, [2, map{}]]}"/></xsl:template>
</xsl:stylesheet>
