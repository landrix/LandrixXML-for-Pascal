<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform" xmlns:xs="http://www.w3.org/2001/XMLSchema">
<!-- a static parameter has no content: XTSE0010 -->
<xsl:param name="p" static="yes">text</xsl:param>
<xsl:template match="/"><r/></xsl:template>
</xsl:stylesheet>
