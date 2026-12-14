<xsl:stylesheet version="2.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform">
<!-- a duplicate key with the option duplicates reject -->
<xsl:template match="/"><o><xsl:value-of select="json-doc('_json.json', map{'duplicates':'reject'})?a"/></o></xsl:template>
</xsl:stylesheet>
