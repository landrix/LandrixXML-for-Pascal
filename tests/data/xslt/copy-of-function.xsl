<?xml version="1.0" encoding="UTF-8"?>
<!-- copy-of#0 and copy-of#1 (XSLT 3.0 18.3): a new tree per node and per
     call, namespaces kept, a relative xml:base applied again to the
     static base URI (xb), other items as they are (the nodes of an
     array not copied) -->
<xsl:stylesheet version="3.0" xmlns:xsl="http://www.w3.org/1999/XSL/Transform"
    xmlns:p="urn:p" exclude-result-prefixes="p">
  <xsl:template match="/">
    <out>
      <xsl:variable name="e" select="/doc/p:e"/>
      <xsl:variable name="c" select="copy-of($e)"/>
      <e1 name="{name($c)}" parent="{empty($c/..)}" root="{$c/root() is $c}" same="{$c is $e}"
          again="{copy-of($e) is copy-of($e)}" deq="{deep-equal($c, $e)}" ns="{sort(in-scope-prefixes($c))}"
          base="{base-uri($c)}" doc="{exists(document-uri($c))}"/>
      <xsl:variable name="d" select="copy-of(/)"/>
      <d1 kind="{$d instance of document-node()}" same="{$d is /}" n="{count($d//node())}"
          base="{base-uri($d/doc/f)}" docuri="{exists(document-uri($d))}"/>
      <xsl:variable name="a" select="copy-of($e/@id)"/>
      <a1 kind="{$a instance of attribute()}" parent="{empty($a/..)}" v="{$a}"/>
      <xsl:variable name="t" select="copy-of($e/b/text())"/>
      <t1 v="{$t}" parent="{empty($t/..)}"/>
      <xsl:variable name="m" select="copy-of((1, 'x', map{1:2}, [1, $e], $e/b/comment(), $e/b/processing-instruction()))"/>
      <m1 n="{count($m)}" arraynode="{$m[4](2) is $e}"
          types="{$m ! (if (. instance of map(*)) then 'map' else if (. instance of array(*)) then 'array'
                  else if (. instance of node()) then name() || ':' || string() else string())}"/>
      <z1><xsl:for-each select="$e/*"><x v="{name(copy-of())}" p="{empty(copy-of()/..)}"/></xsl:for-each></z1>
      <z2 v="{count(/doc/*/copy-of())}" w="{/doc/*/copy-of() ! name()}"/>
      <seq n="{count(copy-of(($e, $e)))}" diff="{let $s := copy-of(($e, $e)) return $s[1] is $s[2]}"
          order="{let $s := copy-of(($e/c, $e/b)) return $s ! name()}"/>
      <fb v="{copy-of#1($e) ! name()}" f0="{$e ! copy-of#0() ! name()}"/>
      <ga v="{generate-id($c) = generate-id($e)}"/>
      <xb v="{ends-with(base-uri(copy-of(/doc/f)), '/sub/sub/')}"/>
    </out>
  </xsl:template>
</xsl:stylesheet>
